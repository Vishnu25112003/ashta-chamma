-- Player accounts. Run once in the Supabase SQL editor (or with psql on a test database).
-- Only the game server reads or writes this table; phones never talk to the database.
create table if not exists public.players (
	id uuid primary key default gen_random_uuid(),
	token_hash text not null unique,          -- SHA-256 of the secret kept on the phone
	name text not null default 'Player',
	avatar int not null default 0,
	level int not null default 1,
	online_wins int not null default 0,       -- arena games won: what the leaderboard ranks by
	data jsonb not null default '{}',         -- coins, items, rewards and stats (see profile.gd)
	created_at timestamptz not null default now(),
	last_seen timestamptz not null default now()
);
create index if not exists players_rank on public.players (online_wins desc, created_at);

-- No policies on purpose: with row level security on, public keys can read nothing.
alter table public.players enable row level security;
do $$ begin
	if exists (select from pg_roles where rolname = 'service_role') then
		grant select, insert, update on public.players to service_role;
	end if;
end $$;

-- Google sign-in (2026-12-31). The function in server/google.ts writes `logins`; the game server reads
-- and deletes a row once, then ties the Google account to a player.
alter table public.players add column if not exists google_id text unique;
create table if not exists public.logins (
	state_hash text primary key,              -- SHA-256 of the random text the phone put in the sign-in link
	google_id text not null,
	created_at timestamptz not null default now()
);
alter table public.logins enable row level security;

-- A phone signs in to a player who already exists: its secret opens that player from now on.
create or replace function public.take_over(guest uuid, owner uuid) returns void language plpgsql as $$
declare h text;
begin
	select token_hash into strict h from public.players where id = guest for update;
	update public.players set token_hash = 'moved-' || gen_random_uuid() where id = guest;
	update public.players set token_hash = h where id = owner;
end $$;
revoke execute on function public.take_over(uuid, uuid) from public;
do $$ begin
	if exists (select from pg_roles where rolname = 'service_role') then
		revoke execute on function public.take_over(uuid, uuid) from anon, authenticated;
		grant execute on function public.take_over(uuid, uuid) to service_role;
		grant select, insert, delete on public.logins to service_role;
	end if;
end $$;
