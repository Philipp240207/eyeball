-- Eyeball: the small database behind today's numbers and friend groups on the public website.
-- Run this once in a Supabase project (SQL Editor, or as a migration).
--
-- Results: one row per finished Daily: a random id made fresh for that Daily, the Daily's number,
-- the total (0 to 500) and the five test scores. No names, no accounts, no contact details.
-- All tables are closed. The website can only call the functions, each granted to the anonymous role.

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

-- Daily No. 1 was 7 December 2026. Players count days in their own time zone, so the
-- functions accept the day before and the day after the server's (UTC) Daily number.
create or replace function public.eyeball_today() returns integer
language sql stable set search_path = '' as $$
  select floor(extract(epoch from (now() - timestamptz '2026-12-07 00:00:00+00')) / 86400)::integer + 1
$$;

-- Save one result. A second result with the same id and day is ignored.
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

-- Everyone's totals for one Daily, without ids.
create or replace function public.day_totals(d integer) returns setof integer
language sql stable security definer set search_path = '' as $$
  select r.total from public.results r where r.day = d order by r.created_at desc limit 2000
$$;

-- "Keep my points out": remove the results sent under one id. Knowing the random id is the proof of ownership.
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

-- Step 7: tonight's numbers per test, and friend groups.

-- Tonight's numbers: every total of the day, and per test the count, the average and ten 10-point bins.
create or replace function public.day_stats(d integer)
returns jsonb language sql stable security definer set search_path to '' as $$
  with r as (select total, scores from public.results where day = d order by created_at desc limit 5000),
  t as (select e.key as test, (e.value::numeric)::integer as sc from r, jsonb_each(r.scores) e
        where e.key ~ '^[a-z]{1,12}$' and jsonb_typeof(e.value) = 'number' and e.value::numeric between 0 and 100),
  ts as (select test, count(*) as n, round(avg(sc))::integer as avg from t group by test),
  tb as (select test, least(width_bucket(sc, 0, 100, 10), 10) as b, count(*) as c from t group by 1, 2)
  select jsonb_build_object(
    'n', (select count(*) from r),
    'totals', coalesce((select jsonb_agg(total order by total) from r), '[]'::jsonb),
    'tests', coalesce((select jsonb_object_agg(ts.test, jsonb_build_object('n', ts.n, 'avg', ts.avg, 'h',
      (select jsonb_agg(coalesce((select tb.c from tb where tb.test = ts.test and tb.b = g), 0) order by g) from generate_series(1, 10) g))) from ts), '{}'::jsonb))
$$;

-- Friend groups. Nicknames and totals are only readable through group_board, by members of the group.
create table if not exists public.groups (
  code text primary key,
  name text not null check (char_length(name) between 1 and 24),
  created_at timestamptz not null default now()
);
create table if not exists public.members (
  code text not null references public.groups(code) on delete cascade,
  member uuid not null,
  nick text not null check (char_length(nick) between 1 and 16),
  joined_at timestamptz not null default now(),
  primary key (code, member)
);
create table if not exists public.member_days (
  code text not null,
  member uuid not null,
  day integer not null,
  total integer not null check (total between 0 and 500),
  primary key (code, member, day),
  foreign key (code, member) references public.members(code, member) on delete cascade
);
create index if not exists members_member_idx on public.members (member);
alter table public.groups enable row level security;
alter table public.members enable row level security;
alter table public.member_days enable row level security;
revoke all on public.groups, public.members, public.member_days from anon, authenticated;

create or replace function public.clean_text(x text, maxlen integer)
returns text language sql immutable set search_path to '' as $$
  select left(btrim(regexp_replace(coalesce(x, ''), '[[:cntrl:]]', '', 'g')), maxlen)
$$;

create or replace function public.create_group(p_name text, p_member uuid, p_nick text)
returns jsonb language plpgsql security definer set search_path to '' as $$
declare nm text := public.clean_text(p_name, 24); nk text := public.clean_text(p_nick, 16); c text; i integer;
begin
  if p_member is null or nm = '' or nk = '' then raise exception 'missing value'; end if;
  if (select count(*) from public.groups g where g.created_at > now() - interval '1 day') >= 2000 then raise exception 'too many new groups today'; end if;
  if (select count(*) from public.members m where m.member = p_member) >= 3 then raise exception 'in too many groups'; end if;
  for i in 1..30 loop
    c := (select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + floor(random() * 32)::integer, 1), '') from generate_series(1, 6));
    exit when not exists (select 1 from public.groups g where g.code = c);
  end loop;
  insert into public.groups (code, name) values (c, nm);
  insert into public.members (code, member, nick) values (c, p_member, nk);
  return jsonb_build_object('code', c, 'name', nm);
end $$;

create or replace function public.group_peek(p_code text)
returns text language sql stable security definer set search_path to '' as $$
  select g.name from public.groups g where g.code = upper(public.clean_text(p_code, 8))
$$;

create or replace function public.join_group(p_code text, p_member uuid, p_nick text)
returns jsonb language plpgsql security definer set search_path to '' as $$
declare c text := upper(public.clean_text(p_code, 8)); nk text := public.clean_text(p_nick, 16); nm text;
begin
  if p_member is null or nk = '' then raise exception 'missing value'; end if;
  select g.name into nm from public.groups g where g.code = c;
  if nm is null then raise exception 'no such group'; end if;
  if not exists (select 1 from public.members m where m.code = c and m.member = p_member) then
    if (select count(*) from public.members m where m.code = c) >= 50 then raise exception 'group is full'; end if;
    if (select count(*) from public.members m where m.member = p_member) >= 3 then raise exception 'in too many groups'; end if;
  end if;
  insert into public.members (code, member, nick) values (c, p_member, nk)
  on conflict (code, member) do update set nick = excluded.nick;
  return jsonb_build_object('code', c, 'name', nm);
end $$;

create or replace function public.leave_group(p_code text, p_member uuid)
returns void language plpgsql security definer set search_path to '' as $$
declare c text := upper(public.clean_text(p_code, 8));
begin
  delete from public.members m where m.code = c and m.member = p_member;
  delete from public.groups g where g.code = c and not exists (select 1 from public.members m where m.code = c);
end $$;

create or replace function public.group_post(p_member uuid, p_day integer, p_total integer)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if p_member is null or p_day is null or p_total is null then raise exception 'missing value'; end if;
  if p_total < 0 or p_total > 500 then raise exception 'total out of range'; end if;
  if p_day < public.eyeball_today() - 1 or p_day > public.eyeball_today() + 1 then raise exception 'not a current Daily'; end if;
  insert into public.member_days (code, member, day, total)
  select m.code, m.member, p_day, p_total from public.members m where m.member = p_member
  on conflict (code, member, day) do nothing;
end $$;

create or replace function public.group_board(p_code text, p_member uuid, p_day integer)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare c text := upper(public.clean_text(p_code, 8)); nm text;
begin
  if not exists (select 1 from public.members m where m.code = c and m.member = p_member) then raise exception 'not a member'; end if;
  select g.name into nm from public.groups g where g.code = c;
  return jsonb_build_object('code', c, 'name', nm, 'members', coalesce((
    select jsonb_agg(jsonb_build_object(
      'nick', m.nick, 'me', m.member = p_member,
      'today', (select d.total from public.member_days d where d.code = c and d.member = m.member and d.day = p_day),
      'week', (select coalesce(sum(d.total), 0) from public.member_days d where d.code = c and d.member = m.member and d.day between p_day - 6 and p_day),
      'days', (select count(*) from public.member_days d where d.code = c and d.member = m.member and d.day between p_day - 6 and p_day)
    ) order by m.joined_at) from public.members m where m.code = c), '[]'::jsonb));
end $$;

revoke all on function public.day_stats(integer), public.group_peek(text), public.create_group(text, uuid, text),
  public.join_group(text, uuid, text), public.leave_group(text, uuid), public.group_post(uuid, integer, integer),
  public.group_board(text, uuid, integer) from public, authenticated;
revoke all on function public.clean_text(text, integer) from public, anon, authenticated;
grant execute on function public.day_stats(integer), public.group_peek(text), public.create_group(text, uuid, text),
  public.join_group(text, uuid, text), public.leave_group(text, uuid), public.group_post(uuid, integer, integer),
  public.group_board(text, uuid, integer) to anon;
