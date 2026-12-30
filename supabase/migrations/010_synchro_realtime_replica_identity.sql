-- Migration 010: Pastikan REPLICA IDENTITY FULL & publikasi Realtime untuk seluruh tabel Synchro
-- Jalankan di Supabase SQL Editor (idempoten).
--
-- Mengapa diperlukan:
-- 1. Menjamin seluruh 8 tabel Synchro tergabung dalam publikasi `supabase_realtime`.
-- 2. Mengatur `REPLICA IDENTITY FULL` agar event DELETE menyertakan kolom penuh
--    (`workspace_id`, `comment_id`, `user_id`, dll.) di payload `old_record`,
--    sehingga filter RLS / `workspace_id` pada Supabase Realtime bekerja penuh untuk DELETE.

do $$
declare
  tbl text;
  tables text[] := array[
    'synchro_projects',
    'synchro_tasks',
    'synchro_meetings',
    'synchro_subtasks',
    'synchro_attachments',
    'synchro_task_comments',
    'synchro_comment_likes',
    'synchro_activity_logs'
  ];
begin
  foreach tbl in array tables loop
    if to_regclass(format('public.%I', tbl)) is null then
      raise notice 'Lewati tabel public.% karena belum dibuat (jalankan 009_create_synchro_tables.sql terlebih dahulu).', tbl;
      continue;
    end if;

    execute format('alter table public.%I replica identity full', tbl);

    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = tbl
    ) then
      execute format('alter publication supabase_realtime add table public.%I', tbl);
    end if;
  end loop;
end $$;
