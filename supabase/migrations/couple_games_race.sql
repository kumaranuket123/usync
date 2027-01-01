-- Car race (lane dodge). A live race travels as Broadcast events on the couple channel; the
-- session row only puts the game in the hub and sends the usual "started a game" push.
-- For the ghost race, each partner's best run per track is kept in race_runs: the lane changes
-- and the time. Apply after games_keep_one_session.sql.

alter table public.game_sessions drop constraint if exists game_sessions_game_type_check;
alter table public.game_sessions add constraint game_sessions_game_type_check
  check (game_type in ('tic_tac_toe', 'quiz', 'would_you_rather', 'cards', 'slap', 'pen_fight', 'race'));

create table if not exists public.race_runs (
  couple_id  uuid not null references public.couples (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  track      text not null check (track in ('easy', 'normal', 'hard')),
  rules      int  not null check (rules between 1 and 1000),
  millis     int  not null check (millis between 1000 and 600000),
  moves      jsonb not null check (jsonb_typeof(moves) = 'array' and pg_column_size(moves) <= 16384),
  updated_at timestamptz not null default now(),
  primary key (couple_id, user_id, track)
);
create index if not exists race_runs_user_idx on public.race_runs (user_id);

alter table public.race_runs enable row level security;

drop policy if exists race_runs_select on public.race_runs;
create policy race_runs_select on public.race_runs for select to authenticated
  using (public.is_active_couple_member(couple_id));

revoke all on public.race_runs from anon, authenticated;
grant select on public.race_runs to authenticated;

-- Keeps the faster run. A run made under newer rules replaces an older one whatever its time.
create or replace function public.save_race_run(p_couple uuid, p_track text, p_rules int, p_millis int, p_moves jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_active_couple_member(p_couple) then raise exception 'Not a member'; end if;
  -- Held until commit, so a disconnect cannot run its cleanup between this check and the insert.
  perform 1 from public.couples where id = p_couple and disconnected_at is null for share;
  if not found then raise exception 'Not a member'; end if;

  insert into public.race_runs as r (couple_id, user_id, track, rules, millis, moves)
  values (p_couple, auth.uid(), p_track, p_rules, p_millis, p_moves)
  on conflict (couple_id, user_id, track) do update
     set rules = excluded.rules, millis = excluded.millis, moves = excluded.moves, updated_at = now()
   where excluded.rules > r.rules or (excluded.rules = r.rules and excluded.millis < r.millis);
end $$;

revoke all on function public.save_race_run(uuid, text, int, int, jsonb) from public, anon;
grant execute on function public.save_race_run(uuid, text, int, int, jsonb) to authenticated;

-- Disconnecting (or deleting an account) removes the runs with everything else shared. A trigger,
-- so disconnect_couple / delete_my_account need not be re-created.
create or replace function public.delete_race_runs_on_disconnect()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  delete from public.race_runs where couple_id = new.id;
  return null;
end $$;

revoke all on function public.delete_race_runs_on_disconnect() from public, anon, authenticated;

drop trigger if exists couples_delete_race_runs on public.couples;
create trigger couples_delete_race_runs after update of disconnected_at on public.couples
  for each row when (new.disconnected_at is not null)
  execute function public.delete_race_runs_on_disconnect();
