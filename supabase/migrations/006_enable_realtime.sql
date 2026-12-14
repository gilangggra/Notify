-- Migration 006: Aktifkan Supabase Realtime untuk tabel kolaboratif (Fase 3 - Step 3.4)
-- Jalankan di Supabase SQL Editor (idempoten).

do $$
declare
  tbl text;
  tables text[] := array[
    'workspaces',
    'workspace_members',
    'pages',
    'page_comments',
    'page_versions',
    'databases',
    'database_fields',
    'database_rows'
  ];
begin
  foreach tbl in array tables loop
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
