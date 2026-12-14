-- Migration 004: Page Comments & Version History (Fase 3 - Notify)
-- Jalankan di Supabase SQL Editor atau via Supabase CLI (idempoten).

-- 1. Tabel page_comments
create table if not exists public.page_comments (
  id uuid primary key default gen_random_uuid(),
  page_id uuid not null references public.pages (id) on delete cascade,
  author_id uuid references auth.users (id) on delete set null,
  author_email text not null,
  content text not null,
  is_resolved boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists page_comments_page_id_idx
  on public.page_comments (page_id);

drop trigger if exists set_page_comments_updated_at on public.page_comments;
create trigger set_page_comments_updated_at
  before update on public.page_comments
  for each row
  execute function public.handle_updated_at();

-- 2. Tabel page_versions
create table if not exists public.page_versions (
  id uuid primary key default gen_random_uuid(),
  page_id uuid not null references public.pages (id) on delete cascade,
  title text not null,
  content jsonb not null default '{}'::jsonb,
  created_by_email text not null,
  created_at timestamptz not null default now()
);

create index if not exists page_versions_page_id_idx
  on public.page_versions (page_id);

-- 3. Row Level Security (RLS)
alter table public.page_comments enable row level security;
alter table public.page_versions enable row level security;

-- Policies: page_comments
drop policy if exists "page_comments_select_member" on public.page_comments;
create policy "page_comments_select_member"
  on public.page_comments for select
  using (
    exists (
      select 1 from public.pages p
      where p.id = page_comments.page_id
        and public.is_workspace_member(p.workspace_id)
    )
  );

drop policy if exists "page_comments_write_editor" on public.page_comments;
create policy "page_comments_write_editor"
  on public.page_comments for all
  using (
    exists (
      select 1 from public.pages p
      where p.id = page_comments.page_id
        and public.can_edit_workspace(p.workspace_id)
    )
  )
  with check (
    exists (
      select 1 from public.pages p
      where p.id = page_comments.page_id
        and public.can_edit_workspace(p.workspace_id)
    )
  );

-- Policies: page_versions
drop policy if exists "page_versions_select_member" on public.page_versions;
create policy "page_versions_select_member"
  on public.page_versions for select
  using (
    exists (
      select 1 from public.pages p
      where p.id = page_versions.page_id
        and public.is_workspace_member(p.workspace_id)
    )
  );

drop policy if exists "page_versions_write_editor" on public.page_versions;
create policy "page_versions_write_editor"
  on public.page_versions for all
  using (
    exists (
      select 1 from public.pages p
      where p.id = page_versions.page_id
        and public.can_edit_workspace(p.workspace_id)
    )
  )
  with check (
    exists (
      select 1 from public.pages p
      where p.id = page_versions.page_id
        and public.can_edit_workspace(p.workspace_id)
    )
  );
