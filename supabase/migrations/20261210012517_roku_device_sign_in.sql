create table jukebox.roku_link_codes (
  device_code_hash text primary key,
  user_code text not null unique,
  expires_at timestamptz not null,
  user_id uuid references auth.users(id) on delete cascade
);

create index roku_link_codes_expires_at_idx on jukebox.roku_link_codes (expires_at);

alter table jukebox.roku_link_codes enable row level security;
revoke all on jukebox.roku_link_codes from public, anon, authenticated;
grant select, insert, update, delete on jukebox.roku_link_codes to service_role;
