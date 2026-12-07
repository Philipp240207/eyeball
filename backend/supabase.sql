-- Eyeball: the small database behind "Compare with other players" on the public website.
-- Run this once in a Supabase project (SQL Editor, or as a migration).
--
-- What it stores: one row per browser per exam day: a random id, the exam number, the total
-- (0 to 500) and the five test scores. No names, no accounts, no contact details.
-- The table itself is closed. The website can only call the three functions at the bottom.

create table if not exists public.results (
  player     uuid        not null,
  day        integer     not null,
  total      integer     not null check (total between 0 and 500),
  scores     jsonb       not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  primary key (player, day)
);
create index if not exists results_day_idx on public.results (day);

alter table public.results enable row level security;
revoke all on table public.results from anon, authenticated;

-- Exam No. 1 was 7 December 2026. Players count days in their own time zone, so the
-- functions accept the day before and the day after the server's (UTC) exam number.
create or replace function public.eyeball_today() returns integer
language sql stable set search_path = '' as $$
  select floor(extract(epoch from (now() - timestamptz '2026-12-07 00:00:00+00')) / 86400)::integer + 1
$$;

-- Save one result. A second result for the same browser and day is ignored.
create or replace function public.submit_result(p uuid, d integer, t integer, s jsonb default '{}'::jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p is null or d is null or t is null then raise exception 'missing value'; end if;
  if t < 0 or t > 500 then raise exception 'total out of range'; end if;
  if d < public.eyeball_today() - 1 or d > public.eyeball_today() + 1 then raise exception 'not a current exam'; end if;
  if s is null or jsonb_typeof(s) <> 'object' or length(s::text) > 300 then s := '{}'::jsonb; end if;
  -- a ceiling per day, so nobody can fill the database with junk
  if (select count(*) from public.results r where r.day = d) >= 20000 then return; end if;
  insert into public.results (player, day, total, scores) values (p, d, t, s)
  on conflict (player, day) do nothing;
end
$$;

-- Everyone's totals for one exam, without ids.
create or replace function public.day_totals(d integer) returns setof integer
language sql stable security definer set search_path = '' as $$
  select r.total from public.results r where r.day = d order by r.created_at desc limit 2000
$$;

-- "Stop sharing": remove every result of one browser. Knowing the random id is the proof of ownership.
create or replace function public.forget_player(p uuid) returns void
language sql security definer set search_path = '' as $$
  delete from public.results r where r.player = p
$$;

revoke execute on function public.eyeball_today() from public, anon, authenticated;
revoke execute on function public.submit_result(uuid, integer, integer, jsonb) from public;
revoke execute on function public.day_totals(integer) from public;
revoke execute on function public.forget_player(uuid) from public;
-- The game has no sign-in, so only the anonymous role may call the three functions.
revoke execute on function public.submit_result(uuid, integer, integer, jsonb) from authenticated;
revoke execute on function public.day_totals(integer) from authenticated;
revoke execute on function public.forget_player(uuid) from authenticated;
grant execute on function public.submit_result(uuid, integer, integer, jsonb) to anon;
grant execute on function public.day_totals(integer) to anon;
grant execute on function public.forget_player(uuid) to anon;
