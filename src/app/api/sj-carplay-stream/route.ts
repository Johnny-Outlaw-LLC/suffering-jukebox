import { NextRequest, NextResponse } from "next/server";
import { isUuid } from "@/lib/artist-rights";
import { createB2DownloadUrl, sisterB2RedirectUrl } from "@/lib/b2-audio";
import { createSjServiceClient } from "@/lib/sj-admin-auth";
import { CARPLAY_URL_SECONDS, carKeyUser, carplayStoragePath, rokuAudioFormat } from "@/lib/carplay-library";
import { loadTrackLyrics } from "@/lib/jukebox-db";
import { LRC_MAX_LINES, parseLrcLines } from "@/lib/lrc";
import { rokuTrackBreak } from "@/lib/roku-breaks";

export const dynamic = "force-dynamic";

function noStore(body: unknown, status = 200) {
  return NextResponse.json(body, { status, headers: { "Cache-Control": "private, no-store, max-age=0" } });
}

async function rokuLyrics(sb: ReturnType<typeof createSjServiceClient>, trackId: string) {
  const { plain, synced } = await loadTrackLyrics(sb, trackId);
  const timed = parseLrcLines(synced);
  if (timed?.some((line) => line.text)) {
    return { timed: true, lines: timed.sort((left, right) => left.t - right.t).slice(0, LRC_MAX_LINES) };
  }
  const lines = (plain?.trim() ?? "").split(/\r?\n/).slice(0, LRC_MAX_LINES)
    .map((text) => ({ text: text.trim() }));
  return lines.some((line) => line.text) ? { timed: false, lines } : null;
}

/// A fresh signed URL for one song, asked for by the phone at the moment the
/// car starts it. Resolving late is the whole point: a URL handed over when
/// the web view was last awake would have expired by the drive.
export async function GET(req: NextRequest) {
  const trackId = req.nextUrl.searchParams.get("track_id") || "";
  if (!isUuid(trackId)) return noStore({ ok: false, error: "Invalid track." }, 400);
  // Listening Party may have no B2 keys of its own. Ask the sister surface
  // from here rather than redirecting the phone: URLSession drops the
  // Authorization header on a cross-host redirect, so the car key never
  // arrived, the listener's own uploads came back 404, and only
  // artist-licensed songs (which need no key) would play.
  const sister = sisterB2RedirectUrl(req.nextUrl.host, req.nextUrl.pathname + req.nextUrl.search);
  if (sister) {
    try {
      const auth = req.headers.get("authorization");
      const res = await fetch(sister, {
        headers: auth ? { authorization: auth } : {},
        cache: "no-store",
        redirect: "manual",
      });
      const body = await res.json().catch(() => ({ ok: false, error: "Could not authorize audio." }));
      return noStore(body, res.status === 200 ? 200 : res.status || 502);
    } catch (error) {
      console.error("[sj-carplay-stream] sister", error);
      return noStore({ ok: false, error: "Could not authorize audio." }, 502);
    }
  }
  try {
    const sb = createSjServiceClient();
    const userId = await carKeyUser(sb, req);
    const forRoku = req.nextUrl.searchParams.get("device") === "roku";
    const [path, until] = await Promise.all([
      carplayStoragePath(sb, trackId, userId, forRoku),
      forRoku && userId ? rokuTrackBreak(sb, userId, trackId) : null,
    ]);
    if (!path) return noStore({ ok: false, error: "Not available in CarPlay." }, 404);
    if (until !== null && (until === 0 || req.nextUrl.searchParams.get("manual") !== "1")) {
      return noStore({ ok: false, blocked: true, until }, 409);
    }
    const wantsLyrics = !!userId && req.nextUrl.searchParams.get("lyrics") === "1";
    const [url, lyrics] = await Promise.all([
      createB2DownloadUrl(path, CARPLAY_URL_SECONDS),
      wantsLyrics ? rokuLyrics(sb, trackId).catch((error) => {
        console.error("[roku:lyrics]", error);
        return null;
      }) : null,
    ]);
    return noStore({
      ok: true, url, expiresIn: CARPLAY_URL_SECONDS,
      ...(forRoku ? { streamFormat: rokuAudioFormat(path) } : {}),
      ...(wantsLyrics ? { lyrics } : {}),
    });
  } catch (error) {
    console.error("[sj-carplay-stream]", error);
    return noStore({ ok: false, error: "Could not authorize audio." }, 500);
  }
}
