import { createHash, randomBytes } from "crypto";
import type { NextRequest } from "next/server";
import type { SupabaseClient, User } from "@supabase/supabase-js";
import { JUKEBOX_SCHEMA } from "@/lib/sj-admin-auth";
import { approvedArtistAudioTracks } from "@/lib/bg-audio-eligibility";
import { audioUploadOwners } from "@/lib/personal-audio";

/// What Roku and CarPlay can stream: the listener's private and shared audio
/// libraries, plus every song an artist has licensed. The list and stream
/// resolver use the same upload owners and give the listener's own file priority.
///
/// Artist-licensed songs follow the mobile-background rule (any approved
/// agreement, any version), because that is what the car is: background play.

export const CARPLAY_URL_SECONDS = 6 * 60 * 60;

export type CarplaySource = "mine" | "artist";

export type CarplayTrack = {
  id: string;
  title: string;
  artist: string;
  album: string | null;
  artworkUrl: string | null;
  durationSeconds: number | null;
  source: CarplaySource;
  shared: boolean;
  addedAt?: string | null;
  releaseDate?: string | null;
  albumId?: string | null;
  artistId?: string | null;
  disc: number | null;
  track: number | null;
};

// ── Keys ────────────────────────────────────────────────────────────

export function newCarKey(): { raw: string; hash: string } {
  const raw = randomBytes(32).toString("base64url");
  return { raw, hash: hashCarKey(raw) };
}

export function hashCarKey(raw: string): string {
  return createHash("sha256").update(raw).digest("hex");
}

function bearer(req: NextRequest): string | null {
  const h = req.headers.get("authorization") || "";
  const m = /^Bearer\s+([A-Za-z0-9_-]{20,200})$/.exec(h.trim());
  return m ? m[1] : null;
}

/// The locker owner a car key belongs to, or null. A missing key is not an
/// error: a signed-out phone still gets the artist-licensed songs.
export async function carKeyUser(sb: SupabaseClient, req: NextRequest): Promise<string | null> {
  const raw = bearer(req);
  if (!raw) return null;
  const { data, error } = await sb.schema(JUKEBOX_SCHEMA)
    .from("carplay_keys").select("id,user_id,last_used_at")
    .eq("token_hash", hashCarKey(raw)).is("revoked_at", null).maybeSingle();
  if (error) throw error;
  if (!data) return null;
  // Stamped at most hourly: a drive resolves a URL per song and none of those
  // writes would tell anybody anything the first one did not.
  const last = data.last_used_at ? Date.parse(data.last_used_at) : 0;
  if (Date.now() - last > 60 * 60 * 1000) {
    await sb.schema(JUKEBOX_SCHEMA).from("carplay_keys")
      .update({ last_used_at: new Date().toISOString() }).eq("id", data.id);
  }
  return data.user_id as string;
}

/// The name the car shows in its corner so the driver can tell the phone is
/// signed in. Full name first, then the part of the email before the @.
export function carDisplayName(user: Pick<User, "email" | "user_metadata"> | null | undefined): string | null {
  const meta = user?.user_metadata || {};
  for (const v of [meta.full_name, meta.name]) {
    if (typeof v === "string" && v.trim()) return v.trim();
  }
  const local = (user?.email || "").split("@")[0];
  return local || null;
}

export async function carKeyAccount(sb: SupabaseClient, userId: string): Promise<{ name: string | null; email: string | null }> {
  const { data } = await sb.auth.admin.getUserById(userId);
  return { name: carDisplayName(data?.user), email: data?.user?.email ?? null };
}

// ── Library ─────────────────────────────────────────────────────────

const CHUNK = 200;

async function inChunks<T>(ids: string[], fetch: (part: string[]) => Promise<T[]>): Promise<T[]> {
  const out: T[] = [];
  for (let i = 0; i < ids.length; i += CHUNK) out.push(...await fetch(ids.slice(i, i + CHUNK)));
  return out;
}

/// Track ids -> car rows. Tracks the catalogue no longer holds are dropped.
async function describe(sb: SupabaseClient, sourceById: Map<string, CarplaySource>,
  durationById: Map<string, number | null>, sharedIds: Set<string>, origin: string, forRoku: boolean): Promise<CarplayTrack[]> {
  const ids = [...sourceById.keys()];
  if (!ids.length) return [];
  const tracks = await inChunks(ids, async (part) => {
    const { data, error } = await sb.schema(JUKEBOX_SCHEMA).from("tracks")
      .select("id,name,album_id,duration_ms,disc_number,track_number").in("id", part);
    if (error) throw error;
    return data ?? [];
  });
  const albumIds = [...new Set(tracks.map((t) => t.album_id).filter(Boolean))];
  const albums = await inChunks(albumIds, async (part) => {
    const { data, error } = await sb.schema(JUKEBOX_SCHEMA).from("albums")
      .select("id,name,art_url,artist_id,release_date").in("id", part);
    if (error) throw error;
    return data ?? [];
  });
  const albumMap = new Map(albums.map((a) => [a.id, a]));
  const artistIds = [...new Set(albums.map((a) => a.artist_id).filter(Boolean))];
  const artists = await inChunks(artistIds, async (part) => {
    const { data, error } = await sb.schema(JUKEBOX_SCHEMA).from("artists")
      .select("id,name").in("id", part);
    if (error) throw error;
    return data ?? [];
  });
  const artistMap = new Map(artists.map((a) => [a.id, a.name as string]));

  return tracks.map((t) => {
    const album = albumMap.get(t.album_id);
    // Uploaded covers are stored site-relative (/album-art/..., /artist-release-art/...).
    const raw = album?.art_url || "";
    const art = /^https:\/\//i.test(raw) ? raw : raw.startsWith("/") && !raw.startsWith("//") ? origin + raw : null;
    const fileSeconds = durationById.get(t.id);
    return {
      id: t.id,
      title: t.name || "Untitled",
      artist: (album && artistMap.get(album.artist_id)) || "Unknown Artist",
      album: album?.name ?? null,
      artworkUrl: art,
      durationSeconds: fileSeconds || (t.duration_ms ? Math.round(t.duration_ms / 1000) : null),
      source: sourceById.get(t.id)!,
      shared: sharedIds.has(t.id),
      ...(forRoku ? { albumId: album?.id ?? null, artistId: album?.artist_id ?? null, releaseDate: album?.release_date ?? null } : {}),
      disc: t.disc_number ?? null,
      track: t.track_number ?? null,
    };
  });
}

export async function carplayLibrary(
  sb: SupabaseClient, userId: string | null, origin: string, forRoku = false,
): Promise<CarplayTrack[]> {
  const sourceById = new Map<string, CarplaySource>();
  const durationById = new Map<string, number | null>();
  const sharedIds = new Set<string>();
  const uploadedAt = new Map<string, string>();

  if (!forRoku) {
    const licensed = await approvedArtistAudioTracks(sb);
    licensed.forEach((row) => sourceById.set(row.track_id, "artist"));
  }

  if (userId) {
    const uploaders = await audioUploadOwners(sb, userId);
    for (const uploader of uploaders) {
      let after: string | null = null;
      const pageSize = 1000;
      for (;;) {
        const query = sb.schema(JUKEBOX_SCHEMA).from("track_audio")
          .select("id,track_id,storage_path,duration_seconds,created_at").eq("uploaded_by", uploader)
          .order("id").limit(pageSize);
        if (after) query.gt("id", after);
        const { data, error } = await query;
        if (error) throw error;
        const rows = data ?? [];
        for (const row of rows) {
          if (!row.storage_path || !isSafeOwnPath(row.storage_path, uploader, row.track_id)) continue;
          if (forRoku && !rokuAudioFormat(row.storage_path)) continue;
          if (sourceById.get(row.track_id) === "mine") continue;
          // Existing clients use "mine" for the private, playable library.
          sourceById.set(row.track_id, "mine");
          durationById.set(row.track_id, Number(row.duration_seconds) || null);
          uploadedAt.set(row.track_id, row.created_at ?? "");
          if (uploader !== userId) sharedIds.add(row.track_id);
        }
        if (rows.length < pageSize) break;
        after = rows[rows.length - 1].id;
      }
    }
  }
  const catalog = await describe(sb, sourceById, durationById, sharedIds, origin, forRoku);
  const described = new Set(catalog.map((track) => track.id));
  const unmatched = [...uploadedAt].filter(([id]) => !described.has(id))
    .sort(([leftId, leftDate], [rightId, rightDate]) => leftDate.localeCompare(rightDate) || leftId.localeCompare(rightId));
  for (const [index, [id, createdAt]] of unmatched.entries()) {
    const date = createdAt.slice(0, 10);
    catalog.push({
      id,
      title: `Upload ${index + 1}${date ? ` · ${date}` : ""}`,
      artist: "Unmatched uploads",
      album: "Uploaded audio",
      artworkUrl: null,
      durationSeconds: durationById.get(id) ?? null,
      source: "mine",
      shared: sharedIds.has(id),
      disc: null,
      track: index + 1,
    });
  }
  return forRoku ? catalog.map(track => ({ ...track, addedAt: uploadedAt.get(track.id) || null })) : catalog;
}

/// The B2 key to sign for one track, applying the same two rules as the
/// library: the caller's own upload, a shared upload, then an artist licence.
export async function carplayStoragePath(
  sb: SupabaseClient, trackId: string, userId: string | null, forRoku = false,
): Promise<string | null> {
  if (userId) {
    const uploaders = await audioUploadOwners(sb, userId);
    const { data, error } = await sb.schema(JUKEBOX_SCHEMA).from("track_audio")
      .select("uploaded_by,storage_path").in("uploaded_by", uploaders).eq("track_id", trackId)
      .order("created_at", { ascending: false });
    if (error) throw error;
    for (const uploader of uploaders) {
      const row = data?.find((item) => item.uploaded_by === uploader && item.storage_path &&
        isSafeOwnPath(item.storage_path, uploader, trackId) && (!forRoku || rokuAudioFormat(item.storage_path)));
      if (row) return row.storage_path;
    }
  }
  if (forRoku) return null;
  const [licensed] = await approvedArtistAudioTracks(sb, [trackId]);
  if (!licensed) return null;
  const { data: audio, error } = await sb.schema(JUKEBOX_SCHEMA).from("track_audio")
    .select("storage_path").eq("id", licensed.track_audio_id).maybeSingle();
  if (error) throw error;
  return audio?.storage_path || null;
}

export function rokuAudioFormat(path: string): string | null {
  const extension = path.slice(path.lastIndexOf(".") + 1).toLowerCase();
  switch (extension) {
    case "mp3":
    case "flac":
    case "wav":
    case "aac":
      return extension;
    case "m4a":
      return "aac";
    default:
      return null;
  }
}

// Mirrors isAuthorizedStoredPath in /api/sj-audio: new uploads live under
// `userId/trackId/`, legacy ones under `trackId/`.
function isSafeOwnPath(path: string, userId: string, trackId: string): boolean {
  if (path.includes("\\") || path.includes("..") || !path.split("/").every(Boolean)) return false;
  return path.startsWith(`${userId}/${trackId}/`) || path.startsWith(`${trackId}/`);
}
