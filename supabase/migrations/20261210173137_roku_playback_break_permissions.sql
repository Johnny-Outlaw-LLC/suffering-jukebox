grant select (id, user_id, track_id, until),
      insert (user_id, user_email, track_id, until),
      update (until)
on table jukebox.blocked_tracks to service_role;
