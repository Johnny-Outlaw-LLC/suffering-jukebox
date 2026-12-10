create table jukebox.audio_library_shares (
  owner_user_id uuid not null references auth.users(id) on delete cascade,
  recipient_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (recipient_user_id, owner_user_id),
  check (owner_user_id <> recipient_user_id)
);

create index audio_library_shares_owner_idx on jukebox.audio_library_shares (owner_user_id);

alter table jukebox.audio_library_shares enable row level security;
revoke all on jukebox.audio_library_shares from public, anon, authenticated;
grant select, insert, delete on jukebox.audio_library_shares to service_role;
