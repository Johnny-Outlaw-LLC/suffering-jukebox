create table jukebox.roku_email_attempts (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('code', 'password')),
  email text not null,
  ip text not null,
  code_hash text,
  attempts integer not null default 0,
  created_at timestamptz not null default now(),
  used_at timestamptz
);

create index roku_email_attempts_email_idx on jukebox.roku_email_attempts (email, kind, created_at desc);
create index roku_email_attempts_ip_idx on jukebox.roku_email_attempts (ip, kind, created_at desc);
create index roku_email_attempts_created_at_idx on jukebox.roku_email_attempts (created_at);

alter table jukebox.roku_email_attempts enable row level security;
revoke all on jukebox.roku_email_attempts from public, anon, authenticated;
grant select, insert, update, delete on jukebox.roku_email_attempts to service_role;
