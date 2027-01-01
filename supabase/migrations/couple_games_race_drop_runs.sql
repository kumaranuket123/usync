-- The lane race was replaced by the delivery race, which stores nothing but its game session
-- (the 'race' type added by couple_games_race.sql stays). Removes the best-run table and what
-- served it. Apply after couple_games_race.sql.

drop trigger if exists couples_delete_race_runs on public.couples;
drop function if exists public.delete_race_runs_on_disconnect();
drop function if exists public.save_race_run(uuid, text, int, int, jsonb);
drop table if exists public.race_runs;
