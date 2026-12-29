-- APPLY AFTER cycle_tracking.sql (it replaces set_cycle_tracker / disconnect_couple / delete_my_account from there).
--
-- Cycle: the partner can log on the tracker's behalf, but only when the tracker has switched that on.
--
--  * couples.cycle_partner_can_log : the tracker's consent. Off by default, only the tracker can change it,
--                                    and it resets whenever the arrangement changes (new tracker, tracking
--                                    off, disconnect, account deletion).
--  * cycle_logs insert             : the author is always the person writing (user_id = auth.uid()); a
--                                    non-tracker is accepted only while the consent is on.
--  * cycle_logs delete             : the author may delete their own entry; the tracker may delete any.

alter table public.couples
  add column if not exists cycle_partner_can_log boolean not null default false;

-- ── The consent switch: only the current tracker ──────────────────────────────────────────────────
create or replace function public.set_cycle_partner_logging(p_couple uuid, p_on boolean)
returns void language plpgsql security definer set search_path = public as $$
declare c public.couples;
begin
  if not public.is_active_couple_member(p_couple) then raise exception 'Not a member'; end if;
  select * into c from public.couples where id = p_couple for update;
  if c.cycle_tracker_id is distinct from auth.uid() then
    raise exception 'Only the person tracking can allow this';
  end if;
  update public.couples set cycle_partner_can_log = coalesce(p_on, false) where id = p_couple;
end $$;

revoke all on function public.set_cycle_partner_logging(uuid, boolean) from public, anon;
grant execute on function public.set_cycle_partner_logging(uuid, boolean) to authenticated;

-- ── A change of tracker ends the old consent ──────────────────────────────────────────────────────
create or replace function public.set_cycle_tracker(p_couple uuid, p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
declare c public.couples;
begin
  if not public.is_active_couple_member(p_couple) then raise exception 'Not a member'; end if;
  if p_user is not null and p_user <> auth.uid() then raise exception 'Only you can start tracking your own cycle'; end if;
  select * into c from public.couples where id = p_couple for update;
  if c.cycle_tracker_id is not distinct from p_user then return; end if;
  delete from public.cycle_logs where couple_id = p_couple;
  update public.couples set cycle_tracker_id = p_user, cycle_partner_can_log = false where id = p_couple;
end $$;

-- ── Who may write and delete entries ──────────────────────────────────────────────────────────────
drop policy if exists cycle_logs_insert on public.cycle_logs;
create policy cycle_logs_insert on public.cycle_logs for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and public.is_active_couple_member(couple_id)
    and exists (
      select 1 from public.couples c
       where c.id = couple_id
         and c.cycle_tracker_id is not null
         and (c.cycle_tracker_id = (select auth.uid()) or c.cycle_partner_can_log)
    )
  );

drop policy if exists cycle_logs_delete on public.cycle_logs;
create policy cycle_logs_delete on public.cycle_logs for delete to authenticated
  using (
    public.is_active_couple_member(couple_id)
    and (
      user_id = (select auth.uid())
      or exists (select 1 from public.couples c where c.id = couple_id and c.cycle_tracker_id = (select auth.uid()))
    )
  );

-- ── Disconnecting or deleting an account also ends the consent ────────────────────────────────────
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
         next_meet_on = null, next_meet_enc = null,
         cycle_tracker_id = null, cycle_partner_can_log = false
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
           next_meet_on = null, next_meet_enc = null,
           cycle_tracker_id = null, cycle_partner_can_log = false
     where id = cid;
    update public.profiles set couple_id = null where couple_id = cid;
  end loop;

  delete from auth.users where id = uid;
end $$;
