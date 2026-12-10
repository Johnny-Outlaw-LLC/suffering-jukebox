import type { SupabaseClient } from "@supabase/supabase-js";
import { JUKEBOX_SCHEMA } from "@/lib/sj-admin-auth";

const PAGE_SIZE = 500;

type PersonalAudioRow = {
  id: string;
  track_id: string | null;
  file_bytes: number | string | null;
};

export async function audioUploadOwners(sb: SupabaseClient, userId: string): Promise<string[]> {
  const { data, error } = await sb.schema(JUKEBOX_SCHEMA).from("audio_library_shares")
    .select("owner_user_id").eq("recipient_user_id", userId).order("created_at").order("owner_user_id");
  if (error) throw error;
  return [userId, ...(data ?? []).map((row) => row.owner_user_id as string)];
}

export async function readPersonalAudio(sb: SupabaseClient, userId: string): Promise<PersonalAudioRow[]> {
  const rows: PersonalAudioRow[] = [];
  let after: string | undefined;

  for (;;) {
    const query = sb.schema(JUKEBOX_SCHEMA)
      .from("track_audio")
      .select("id,track_id,file_bytes")
      .eq("uploaded_by", userId)
      .order("id")
      .limit(PAGE_SIZE);
    if (after) query.gt("id", after);
    const { data, error } = await query;
    if (error) throw error;

    const page: PersonalAudioRow[] = data ?? [];
    rows.push(...page);
    if (page.length < PAGE_SIZE) return rows;
    after = page[page.length - 1].id;
  }
}
