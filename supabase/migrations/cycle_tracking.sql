-- APPLY AFTER couple_games.sql (it replaces the live disconnect_couple / delete_my_account built there).
--
-- Cycle tracking: one partner (the tracker) logs her period, the other (the supporter) sees the phase.
--
-- Health data, so it is sealed from day one (like moods): the server stores only who logged and when,
-- and one opaque ciphertext. Phases, predictions, reminders and nudges are all worked out on the phones.
--
--  * couples.cycle_tracker_id : who tracks (null = nobody yet). Readable, so the server can refuse a
--                               log from the wrong person. It says WHO tracks, never anything about the cycle.
--  * cycle_logs               : id, couple, author, time, and `enc` (type, date, flow, symptoms, note).

-- ── Who tracks ────────────────────────────────────────────────────────────────────────────────────
alter table public.couples
  add column if not exists cycle_tracker_id uuid references auth.users(id) on delete set null;
create index if not exists couples_cycle_tracker_idx on public.couples (cycle_tracker_id) where cycle_tracker_id is not null;

-- Like every couple state change this goes through an RPC. Tracking is opt-in: a partner can make
-- THEMSELVES the tracker, and either partner can switch it off (p_user null), but nobody can be made
-- the tracker by the other. A change of tracker clears the old entries, so a new arrangement never
-- inherits (or exposes) someone else's history.
create or replace function public.set_cycle_tracker(p_couple uuid, p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
declare c public.couples;
begin
  if not public.is_active_couple_member(p_couple) then raise exception 'Not a member'; end if;
  if p_user is not null and p_user <> auth.uid() then raise exception 'Only you can start tracking your own cycle'; end if;
  select * into c from public.couples where id = p_couple for update;
  if c.cycle_tracker_id is not distinct from p_user then return; end if;
  delete from public.cycle_logs where couple_id = p_couple;
  update public.couples set cycle_tracker_id = p_user where id = p_couple;
end $$;

revoke all on function public.set_cycle_tracker(uuid, uuid) from public, anon;
grant execute on function public.set_cycle_tracker(uuid, uuid) to authenticated;

-- ── The logs ──────────────────────────────────────────────────────────────────────────────────────
create table if not exists public.cycle_logs (
  id        uuid primary key,
  couple_id uuid not null references public.couples(id) on delete cascade,
  user_id   uuid not null references auth.users(id) on delete cascade,
  logged_at timestamptz not null default now(),
  -- Always sealed: there is no readable column to fall back on.
  enc       text not null check (enc like 'u1:%' and char_length(enc) <= 4096)
);
create index if not exists cycle_logs_couple_idx on public.cycle_logs (couple_id, logged_at desc);
create index if not exists cycle_logs_user_idx   on public.cycle_logs (user_id);

alter table public.cycle_logs enable row level security;

-- Both partners read (the supporter needs the phase); only the tracker writes.
drop policy if exists cycle_logs_select on public.cycle_logs;
create policy cycle_logs_select on public.cycle_logs for select to authenticated
  using (public.is_couple_member(couple_id));

drop policy if exists cycle_logs_insert on public.cycle_logs;
create policy cycle_logs_insert on public.cycle_logs for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and public.is_active_couple_member(couple_id)
    and exists (select 1 from public.couples c where c.id = couple_id and c.cycle_tracker_id = (select auth.uid()))
  );

-- The tracker can take back one of her own entries (a wrong tap). Entries are never edited: the
-- ciphertext is bound to its row id, so a fix is a delete plus a new entry.
drop policy if exists cycle_logs_delete on public.cycle_logs;
create policy cycle_logs_delete on public.cycle_logs for delete to authenticated
  using (user_id = (select auth.uid()) and public.is_active_couple_member(couple_id));

revoke all on public.cycle_logs from anon, authenticated;
grant select on public.cycle_logs to authenticated;
grant insert (id, couple_id, user_id, logged_at, enc) on public.cycle_logs to authenticated;
grant delete on public.cycle_logs to authenticated;

-- The supporter's phone updates live when she logs.
alter table public.cycle_logs replica identity full;
do $$
begin
  if not exists (select 1 from pg_publication_tables
                  where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'cycle_logs') then
    alter publication supabase_realtime add table public.cycle_logs;
  end if;
end $$;

-- ── Notifications: a "cycle" kind for the optional "period started" heads-up ──────────────────────
alter type public.notif_type add value if not exists 'cycle';

-- ── Disconnecting or deleting an account removes the cycle data with everything else shared ───────
create or replace function public.disconnect_couple(p_couple uuid)
returns void language plpgsql security definer set search_path = public as $$
declare c public.couples;
begin
  select * into c from public.couples where id = p_couple for update;
  if not found or auth.uid() not in (c.user_a_id, c.user_b_id) then raise exception 'Not a member'; end if;
  if c.disconnected_at is not null then return; end if;

  delete from public.moods            where couple_id = p_couple;
  delete from public.memories         where couple_id = p_couple;
  delete from public.milestones       where couple_id = p_couple;
  delete from public.notifications    where couple_id = p_couple;
  delete from public.canvas_strokes   where couple_id = p_couple;
  delete from public.locations        where couple_id = p_couple;
  delete from public.couple_activity  where couple_id = p_couple;
  delete from public.question_answers where couple_id = p_couple;
  delete from public.bucket_items     where couple_id = p_couple;
  delete from public.game_sessions    where couple_id = p_couple;
  delete from public.cycle_logs       where couple_id = p_couple;
  delete from public.couple_keys      where couple_id = p_couple;

  update public.couples
     set disconnected_at = now(), disconnect_requested_by = null,
         streak_days = 0, streak_last_day = null, total_moments = 0,
         next_meet_on = null, next_meet_enc = null, cycle_tracker_id = null
   where id = p_couple;
  update public.profiles set couple_id = null where couple_id = p_couple;
end $$;

create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  cid uuid;
begin
  if uid is null then raise exception 'Not signed in'; end if;

  for cid in select id from public.couples where uid in (user_a_id, user_b_id) loop
    delete from public.moods            where couple_id = cid;
    delete from public.memories         where couple_id = cid;
    delete from public.milestones       where couple_id = cid;
    delete from public.notifications    where couple_id = cid;
    delete from public.canvas_strokes   where couple_id = cid;
    delete from public.locations        where couple_id = cid;
    delete from public.couple_activity  where couple_id = cid;
    delete from public.question_answers where couple_id = cid;
    delete from public.bucket_items     where couple_id = cid;
    delete from public.game_sessions    where couple_id = cid;
    delete from public.cycle_logs       where couple_id = cid;
    delete from public.couple_keys      where couple_id = cid;

    update public.couples
       set disconnected_at = coalesce(disconnected_at, now()), disconnect_requested_by = null,
           streak_days = 0, streak_last_day = null, total_moments = 0,
           next_meet_on = null, next_meet_enc = null, cycle_tracker_id = null
     where id = cid;
    update public.profiles set couple_id = null where couple_id = cid;
  end loop;

  delete from auth.users where id = uid;
end $$;
