import { createSjServiceClient, JUKEBOX_SCHEMA } from "@/lib/sj-admin-auth";

type ServiceClient = ReturnType<typeof createSjServiceClient>;

function activeUntil(until: string | null, now: number): number | null {
  if (until === null) return 0;
  const timestamp = Date.parse(until);
  return timestamp > now ? Math.ceil(timestamp / 1000) : null;
}

export async function rokuPlaybackBreaks(sb: ServiceClient, userId: string) {
  const breaks = new Map<string, number>();
  const now = Date.now();
  const pageSize = 500;
  for (let offset = 0; ; offset += pageSize) {
    const { data, error } = await sb.schema(JUKEBOX_SCHEMA).from("blocked_tracks")
      .select("track_id,until").eq("user_id", userId).order("id").range(offset, offset + pageSize - 1);
    if (error) throw error;
    for (const row of data ?? []) {
      const timestamp = activeUntil(row.until, now);
      if (timestamp !== null) breaks.set(row.track_id, timestamp);
    }
    if (!data || data.length < pageSize) return breaks;
  }
}

export async function rokuTrackBreak(sb: ServiceClient, userId: string, trackId: string) {
  const { data, error } = await sb.schema(JUKEBOX_SCHEMA).from("blocked_tracks")
    .select("until").eq("user_id", userId).eq("track_id", trackId).maybeSingle();
  if (error) throw error;
  return data ? activeUntil(data.until, Date.now()) : null;
}
