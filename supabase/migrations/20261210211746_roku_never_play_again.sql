-- Roku Take a Break gains "Never play again": a null p_until now means forever,
-- matching blocked_tracks.until (null = never play again). A permanent block is
-- never shortened, and it replaces any timed break on the same track.
create or replace function jukebox.set_roku_playback_break(
  p_user_id uuid,
  p_user_email text,
  p_track_id uuid,
  p_scope text,
  p_until timestamptz
)
returns boolean
language plpgsql
security invoker
set search_path = ''
as $$
declare
  source_album uuid;
  source_artist uuid;
begin
  if p_user_id is null or (p_until is not null and p_until <= now())
    or p_scope is null or p_scope not in ('song', 'album', 'artist') then
    return false;
  end if;

  select track.album_id, album.artist_id
    into source_album, source_artist
    from jukebox.tracks as track
    left join jukebox.albums as album on album.id = track.album_id
    where track.id = p_track_id;

  if not found
    or (p_scope = 'album' and source_album is null)
    or (p_scope = 'artist' and source_artist is null) then
    return false;
  end if;

  insert into jukebox.blocked_tracks as existing (user_id, user_email, track_id, until)
  select p_user_id, p_user_email, track.id, p_until
  from jukebox.tracks as track
  left join jukebox.albums as album on album.id = track.album_id
  where (p_scope = 'song' and track.id = p_track_id)
     or (p_scope = 'album' and track.album_id = source_album)
     or (p_scope = 'artist' and album.artist_id = source_artist)
  order by track.id
  on conflict (user_id, track_id) do update
    set until = excluded.until
    where existing.until is not null
      and (excluded.until is null or existing.until < excluded.until);

  return true;
end;
$$;

revoke all on function jukebox.set_roku_playback_break(uuid, text, uuid, text, timestamptz)
  from public, anon, authenticated;
grant execute on function jukebox.set_roku_playback_break(uuid, text, uuid, text, timestamptz)
  to service_role;
