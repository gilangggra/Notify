-- Migration 009: Synchro / My Task Tables & RLS Policies (Notify)
-- Jalankan di Supabase SQL Editor (idempoten).
-- Menggunakan bucket `workspace-assets` dari Migration 005 untuk file lampiran.

-- 1. synchro_projects
create table if not exists public.synchro_projects (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  title text not null,
  description text not null default '',
  status text not null default 'in_progress',
  priority text not null default 'medium',
  progress integer not null default 0,
  tags_json text not null default '[]',
  assignees_json text not null default '[]',
  due_date timestamptz not null,
  is_favorite boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists synchro_projects_workspace_id_idx
  on public.synchro_projects (workspace_id);

drop trigger if exists set_synchro_projects_updated_at on public.synchro_projects;
create trigger set_synchro_projects_updated_at
  before update on public.synchro_projects
  for each row
  execute function public.handle_updated_at();

-- 2. synchro_tasks
create table if not exists public.synchro_tasks (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  project_id uuid references public.synchro_projects (id) on delete set null,
  title text not null,
  description text not null default '',
  status text not null default 'todo',
  priority text not null default 'medium',
  progress integer not null default 0,
  tags_json text not null default '[]',
  assignees_json text not null default '[]',
  due_date timestamptz not null,
  time_slot text,
  attachment_name text,
  attachment_size text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists synchro_tasks_workspace_id_idx
  on public.synchro_tasks (workspace_id);
create index if not exists synchro_tasks_project_id_idx
  on public.synchro_tasks (project_id);

drop trigger if exists set_synchro_tasks_updated_at on public.synchro_tasks;
create trigger set_synchro_tasks_updated_at
  before update on public.synchro_tasks
  for each row
  execute function public.handle_updated_at();

-- 3. synchro_meetings
create table if not exists public.synchro_meetings (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  title text not null,
  meeting_date timestamptz not null,
  time_range text not null,
  participants_json text not null default '[]',
  attachment_count integer not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists synchro_meetings_workspace_id_idx
  on public.synchro_meetings (workspace_id);

-- 4. synchro_task_comments
create table if not exists public.synchro_task_comments (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  target_type text not null,
  target_id text not null,
  parent_comment_id uuid references public.synchro_task_comments (id) on delete cascade,
  author_name text not null,
  author_email text not null,
  content text not null,
  attachment_name text,
  attachment_size text,
  likes_count integer not null default 0,
  is_liked boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists synchro_task_comments_workspace_target_idx
  on public.synchro_task_comments (workspace_id, target_type, target_id);

-- 5. synchro_activity_logs
create table if not exists public.synchro_activity_logs (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  actor_name text not null,
  action_text text not null,
  target_title text not null,
  target_type text not null,
  target_id text not null,
  is_mention boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists synchro_activity_logs_workspace_id_idx
  on public.synchro_activity_logs (workspace_id);

-- 6. synchro_subtasks
create table if not exists public.synchro_subtasks (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.synchro_tasks (id) on delete cascade,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  section_title text not null default 'Our Design Process',
  title text not null,
  note text not null default '',
  is_done boolean not null default false,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists synchro_subtasks_task_id_idx
  on public.synchro_subtasks (task_id);

-- 7. synchro_attachments (file disimpan di Supabase Storage bucket `workspace-assets`)
create table if not exists public.synchro_attachments (
  id uuid primary key default gen_random_uuid(),
  target_type text not null,
  target_id text not null,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  file_name text not null,
  file_size text not null,
  file_path text, -- URL Supabase Storage (https://...) atau fallback path lokal
  created_at timestamptz not null default now()
);

create index if not exists synchro_attachments_target_idx
  on public.synchro_attachments (target_type, target_id);

-- 8. Row Level Security (RLS)
alter table public.synchro_projects enable row level security;
alter table public.synchro_tasks enable row level security;
alter table public.synchro_meetings enable row level security;
alter table public.synchro_task_comments enable row level security;
alter table public.synchro_activity_logs enable row level security;
alter table public.synchro_subtasks enable row level security;
alter table public.synchro_attachments enable row level security;

-- Helper policies untuk setiap tabel workspace-scoped
do $$
declare
  tbl text;
begin
  foreach tbl in array array[
    'synchro_projects',
    'synchro_tasks',
    'synchro_meetings',
    'synchro_task_comments',
    'synchro_activity_logs',
    'synchro_subtasks',
    'synchro_attachments'
  ]
  loop
    execute format('drop policy if exists "%s_select_member" on public.%I', tbl, tbl);
    execute format(
      'create policy "%s_select_member" on public.%I for select using (public.is_workspace_member(workspace_id))',
      tbl, tbl
    );

    execute format('drop policy if exists "%s_write_editor" on public.%I', tbl, tbl);
    execute format(
      'create policy "%s_write_editor" on public.%I for all using (public.can_edit_workspace(workspace_id)) with check (public.can_edit_workspace(workspace_id))',
      tbl, tbl
    );
  end loop;
end $$;

-- 9. Like komentar per-user agar status like antar anggota tidak saling menimpa
create table if not exists public.synchro_comment_likes (
  comment_id uuid not null references public.synchro_task_comments (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (comment_id, user_id)
);

create index if not exists synchro_comment_likes_workspace_idx
  on public.synchro_comment_likes (workspace_id);

alter table public.synchro_comment_likes enable row level security;

drop policy if exists "synchro_comment_likes_select_member" on public.synchro_comment_likes;
create policy "synchro_comment_likes_select_member"
  on public.synchro_comment_likes for select
  using (public.is_workspace_member(workspace_id));

drop policy if exists "synchro_comment_likes_insert_self" on public.synchro_comment_likes;
create policy "synchro_comment_likes_insert_self"
  on public.synchro_comment_likes for insert
  with check (
    auth.uid() = user_id
    and public.is_workspace_member(workspace_id)
  );

drop policy if exists "synchro_comment_likes_delete_self" on public.synchro_comment_likes;
create policy "synchro_comment_likes_delete_self"
  on public.synchro_comment_likes for delete
  using (
    auth.uid() = user_id
    and public.is_workspace_member(workspace_id)
  );

-- 10. Aktifkan Supabase Realtime untuk seluruh tabel Synchro (idempoten)
do $$
declare
  tbl text;
  tables text[] := array[
    'synchro_projects',
    'synchro_tasks',
    'synchro_meetings',
    'synchro_task_comments',
    'synchro_comment_likes',
    'synchro_activity_logs',
    'synchro_subtasks',
    'synchro_attachments'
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
