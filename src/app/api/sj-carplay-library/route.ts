import { NextRequest, NextResponse } from "next/server";
import { createSjServiceClient, JUKEBOX_SCHEMA } from "@/lib/sj-admin-auth";
import { carKeyAccount, carKeyUser, carplayLibrary } from "@/lib/carplay-library";
import { rokuPlaybackBreaks } from "@/lib/roku-breaks";

export const dynamic = "force-dynamic";

async function rokuFavoriteTracks(sb: ReturnType<typeof createSjServiceClient>, userId: string) {
  const favorites = new Set<string>();
  const pageSize = 500;
  for (let offset = 0; ; offset += pageSize) {
    const { data, error } = await sb.schema(JUKEBOX_SCHEMA).from("track_reactions")
      .select("track_id")
      .eq("user_id", userId)
      .eq("reaction", "heart")
      .order("id")
      .range(offset, offset + pageSize - 1);
    if (error) throw error;
    for (const row of data ?? []) if (row.track_id) favorites.add(row.track_id);
    if (!data || data.length < pageSize) return favorites;
  }
}

/// Everything the car can stream: the key holder's own uploads plus every
/// artist-licensed song. No key still answers, with the licensed songs only.
/// `signedIn: false` while the phone sent a key means that key is dead (revoked
/// by a sign-out elsewhere), and the page issues a fresh one on next launch.
/// Metadata only - URLs are resolved one song at a time by /api/sj-carplay-stream.
export async function GET(req: NextRequest) {
  try {
    const sb = createSjServiceClient();
    const userId = await carKeyUser(sb, req);
    const forRoku = req.nextUrl.searchParams.get("device") === "roku";
    const [tracks, account, favorites, breaks] = await Promise.all([
      carplayLibrary(sb, userId, req.nextUrl.origin, forRoku),
      userId ? carKeyAccount(sb, userId).catch(() => null) : null,
      forRoku && userId ? rokuFavoriteTracks(sb, userId).catch(error => {
        console.error("[roku:library-favorites]", error);
        return null;
      }) : null,
      forRoku && userId ? rokuPlaybackBreaks(sb, userId) : null,
    ]);
    return NextResponse.json(
      { ok: true, signedIn: Boolean(userId), account,
        tracks: favorites ? tracks.map(track => ({ ...track, favorite: favorites.has(track.id) })) : tracks,
        ...(breaks ? { breaks: Object.fromEntries(tracks.filter(track => breaks.has(track.id))
          .map(track => [track.id, breaks.get(track.id)])) } : {}) },
      { headers: { "Cache-Control": "private, no-store, max-age=0" } },
    );
  } catch (error) {
    console.error("[sj-carplay-library]", error);
    return NextResponse.json({ ok: false, error: "Could not load the CarPlay library." }, { status: 500 });
  }
}
