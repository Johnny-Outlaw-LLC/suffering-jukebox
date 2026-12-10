import { cleanEmail } from "@/lib/playlist-grants";
import { createSjServiceClient, JUKEBOX_SCHEMA } from "@/lib/sj-admin-auth";

type Service = ReturnType<typeof createSjServiceClient>;

export type PlaylistEntry = {
  id: string;
  playlist_id: string;
  track_id: string;
  position: number;
  added_by_email: string | null;
  added_by_name: string | null;
};

export async function visiblePlaylists(sb: Service, email: string) {
  const db = sb.schema(JUKEBOX_SCHEMA);
  const [publicRows, mine, grants, legacy, blocks] = await Promise.all([
    db.from("playlists").select("*").eq("is_public", true).order("created_at", { ascending: false }),
    email ? db.from("playlists").select("*").eq("user_email", email).order("created_at", { ascending: false }) : null,
    email ? db.from("playlist_grants").select("playlist_id").eq("principal", email).eq("can_view", true) : null,
    email ? db.from("playlist_access").select("playlist_id").eq("recipient_email", email) : null,
    email ? db.from("user_blocks").select("blocked_email").eq("blocker_email", email) : null,
  ]);
  const failure = [publicRows, mine, grants, legacy, blocks].find((result) => result?.error);
  if (failure?.error) throw failure.error;

  const invitedIds = [...new Set([...(grants?.data ?? []), ...(legacy?.data ?? [])].map((row) => row.playlist_id))];
  const invited: NonNullable<typeof publicRows.data> = [];
  for (let start = 0; start < invitedIds.length; start += 150) {
    const { data, error } = await db.from("playlists").select("*").in("id", invitedIds.slice(start, start + 150));
    if (error) throw error;
    invited.push(...(data ?? []));
  }
  const blocked = new Set((blocks?.data ?? []).map((row) => cleanEmail(row.blocked_email)));
  const seen = new Set<string>();
  return [...(publicRows.data ?? []), ...(mine?.data ?? []), ...invited].filter((row) => {
    if (seen.has(row.id) || blocked.has(cleanEmail(row.user_email))) return false;
    seen.add(row.id);
    return true;
  });
}

export async function playlistEntries(sb: Service, playlistIds: string[]): Promise<PlaylistEntry[]> {
  const entries: PlaylistEntry[] = [];
  const pageSize = 1000;
  for (let start = 0; start < playlistIds.length; start += 150) {
    const ids = playlistIds.slice(start, start + 150);
    for (let offset = 0; ; offset += pageSize) {
      const { data, error } = await sb.schema(JUKEBOX_SCHEMA).from("playlist_tracks")
        .select("id,playlist_id,track_id,position,added_by_email,added_by_name")
        .in("playlist_id", ids).order("position").order("id").range(offset, offset + pageSize - 1);
      if (error) throw error;
      entries.push(...(data ?? []));
      if (!data || data.length < pageSize) break;
    }
  }
  return entries;
}
