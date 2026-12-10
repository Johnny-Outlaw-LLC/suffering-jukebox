import { NextRequest, NextResponse } from "next/server";
import { carKeyAccount, carKeyUser } from "@/lib/carplay-library";
import { playlistEntries, visiblePlaylists } from "@/lib/playlist-browser";
import { cleanEmail } from "@/lib/playlist-grants";
import { createSjServiceClient } from "@/lib/sj-admin-auth";

function reply(body: object, status = 200) {
  return NextResponse.json(body, { status, headers: { "Cache-Control": "private, no-store" } });
}

export async function GET(req: NextRequest) {
  try {
    const sb = createSjServiceClient();
    const userId = await carKeyUser(sb, req);
    if (!userId) return reply({ ok: false, error: "Sign in to browse playlists." }, 401);
    const account = await carKeyAccount(sb, userId);
    const email = cleanEmail(account.email);
    if (!email) return reply({ ok: false, error: "Sign in to browse playlists." }, 401);

    const rows = await visiblePlaylists(sb, email);
    const entries = await playlistEntries(sb, rows.map((row) => row.id));
    const songIds = new Map<string, string[]>();
    for (const entry of entries) {
      const ids = songIds.get(entry.playlist_id) ?? [];
      ids.push(entry.track_id);
      songIds.set(entry.playlist_id, ids);
    }

    const playlists = rows.map((row) => ({
      id: row.id,
      name: row.name,
      owner: cleanEmail(row.user_email) === email ? "" : (row.user_name ?? ""),
      group: cleanEmail(row.user_email) === email ? 0 : (row.is_public ? 2 : 1),
      added_at: row.created_at ?? null,
      track_ids: songIds.get(row.id) ?? [],
    })).sort((a, b) => a.group - b.group || a.name.localeCompare(b.name));
    return reply({ ok: true, playlists });
  } catch (error) {
    console.error("[roku:playlists]", error);
    return reply({ ok: false, error: "Could not load playlists." }, 500);
  }
}
