import { NextRequest, NextResponse } from "next/server";
import { isUuid } from "@/lib/artist-rights";
import { carKeyAccount, carKeyUser, carplayStoragePath } from "@/lib/carplay-library";
import { rokuPlaybackBreaks } from "@/lib/roku-breaks";
import { createSjServiceClient, JUKEBOX_SCHEMA } from "@/lib/sj-admin-auth";

export const dynamic = "force-dynamic";

const durations = new Set([7, 30, 90, 180]);

// Roku's FormatJson can lowercase keys (trackId arrives as trackid), so read
// body fields without caring about case. An exact match still wins.
function field(body: unknown, name: string): unknown {
  if (!body || typeof body !== "object") return undefined;
  const record = body as Record<string, unknown>;
  if (name in record) return record[name];
  const lower = name.toLowerCase();
  const key = Object.keys(record).find(k => k.toLowerCase() === lower);
  return key === undefined ? undefined : record[key];
}

function reply(body: object, status = 200) {
  return NextResponse.json(body, { status, headers: { "Cache-Control": "private, no-store" } });
}

export async function GET(req: NextRequest) {
  try {
    const sb = createSjServiceClient();
    const userId = await carKeyUser(sb, req);
    if (!userId) return reply({ ok: false, error: "Sign in to read playback breaks." }, 401);
    return reply({ ok: true, breaks: Object.fromEntries(await rokuPlaybackBreaks(sb, userId)) });
  } catch (error) {
    console.error("[roku:breaks]", error);
    return reply({ ok: false, error: "Could not read playback breaks." }, 500);
  }
}

export async function POST(req: NextRequest) {
  try {
    const sb = createSjServiceClient();
    const userId = await carKeyUser(sb, req);
    if (!userId) return reply({ ok: false, error: "Sign in to set a playback break." }, 401);
    const body = await req.json().catch(() => null);
    const rawTrackId = field(body, "trackId");
    const trackId = typeof rawTrackId === "string" ? rawTrackId : "";
    const scope = field(body, "scope");
    const days = field(body, "days");
    // days "never" is Never play again: a block with no end date.
    const forever = days === "never";
    if (!isUuid(trackId) || (scope !== "song" && scope !== "album" && scope !== "artist") || (!forever && !(typeof days === "number" && durations.has(days)))) {
      return reply({ ok: false, error: "Choose a song, album, or artist and a break duration." }, 400);
    }

    const [path, account] = await Promise.all([
      carplayStoragePath(sb, trackId, userId, true),
      carKeyAccount(sb, userId),
    ]);
    if (!account.email) return reply({ ok: false, error: "Sign in to set a playback break." }, 401);
    if (!path) return reply({ ok: false, error: "This track is unavailable in your library." }, 404);

    const until = forever ? null : new Date(Date.now() + Number(days) * 86_400_000);
    const { data, error } = await sb.schema(JUKEBOX_SCHEMA).rpc("set_roku_playback_break", {
      p_user_id: userId, p_user_email: account.email, p_track_id: trackId,
      p_scope: scope, p_until: until ? until.toISOString() : null,
    });
    if (error) throw error;
    if (!data) return reply({ ok: false, error: "This upload has no matching catalog entry." }, 404);
    // 0 means forever, the same convention GET uses.
    return reply({ ok: true, until: until ? Math.ceil(until.getTime() / 1000) : 0 });
  } catch (error) {
    console.error("[roku:breaks]", error);
    return reply({ ok: false, error: "Could not save that playback break." }, 500);
  }
}
