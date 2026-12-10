import { NextRequest, NextResponse } from "next/server";
import { isUuid } from "@/lib/artist-rights";
import { carKeyUser, carplayStoragePath } from "@/lib/carplay-library";
import { createSjServiceClient, JUKEBOX_SCHEMA } from "@/lib/sj-admin-auth";

export const dynamic = "force-dynamic";

type ServiceClient = ReturnType<typeof createSjServiceClient>;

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

// The same heart the web player and CarPlay send: one row per press in
// jukebox.track_reactions, so a heart from the TV moves the web counter,
// the Favorites sort and the artist stats exactly as a tap on the phone does.
async function heartCounts(sb: ServiceClient, trackId: string, userId: string) {
  const hearts = () => sb.schema(JUKEBOX_SCHEMA).from("track_reactions")
    .select("id", { count: "exact", head: true }).eq("track_id", trackId).eq("reaction", "heart");
  const [all, mine] = await Promise.all([hearts(), hearts().eq("user_id", userId)]);
  if (all.error) throw all.error;
  if (mine.error) throw mine.error;
  return { hearts: all.count ?? 0, mine: mine.count ?? 0 };
}

const deviceId = (value: unknown): string | null => {
  if (typeof value !== "string") return null;
  const clean = value.trim();
  return clean.length >= 8 && clean.length <= 100 ? clean : null;
};

const positionMs = (value: unknown): number | null =>
  typeof value === "number" && Number.isFinite(value) && value >= 0
    ? Math.min(Math.round(value), 86_400_000)
    : null;

export async function GET(req: NextRequest) {
  try {
    const sb = createSjServiceClient();
    const userId = await carKeyUser(sb, req);
    if (!userId) return reply({ ok: false, error: "Sign in to see hearts." }, 401);
    const trackId = req.nextUrl.searchParams.get("trackId") ?? "";
    if (!isUuid(trackId)) return reply({ ok: false, error: "Invalid track." }, 400);
    return reply({ ok: true, ...await heartCounts(sb, trackId, userId) });
  } catch (error) {
    console.error("[roku:hearts]", error);
    return reply({ ok: false, error: "Could not load hearts." }, 500);
  }
}

export async function POST(req: NextRequest) {
  try {
    const sb = createSjServiceClient();
    const userId = await carKeyUser(sb, req);
    if (!userId) return reply({ ok: false, error: "Sign in to heart a song." }, 401);
    const body = await req.json().catch(() => null);
    const rawTrackId = field(body, "trackId");
    const trackId = typeof rawTrackId === "string" ? rawTrackId : "";
    // A Roku that cannot report its id still gets its heart saved: the device
    // id is only a label, and some sideloaded channels report an empty one.
    const device = deviceId(field(body, "deviceId")) ?? "roku";
    if (!isUuid(trackId)) return reply({ ok: false, error: "Invalid track." }, 400);
    // Only songs this account can actually play on the Roku, so a key cannot
    // be used to pile hearts onto arbitrary catalog tracks.
    if (!await carplayStoragePath(sb, trackId, userId, true)) {
      return reply({ ok: false, error: "This track is unavailable in your library." }, 404);
    }
    const { error } = await sb.schema(JUKEBOX_SCHEMA).from("track_reactions").insert({
      track_id: trackId, reaction: "heart", user_id: userId, device_id: device,
      position_ms: positionMs(field(body, "positionMs")),
    });
    if (error) throw error;
    return reply({ ok: true, ...await heartCounts(sb, trackId, userId) });
  } catch (error) {
    console.error("[roku:hearts]", error);
    return reply({ ok: false, error: "Could not save that heart." }, 500);
  }
}
