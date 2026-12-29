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
