-- purge-chat ran every minute (1,440 runs a day) for work that is rarely there.
-- Run it once a day instead: it deletes mailbox rows past their 14-day life and
-- removes the queued sealed photo / voice files from Storage.
select cron.unschedule('purge-chat') where exists (select 1 from cron.job where jobname = 'purge-chat');
select cron.schedule('purge-chat', '15 3 * * *', $$select public.purge_chat()$$);
