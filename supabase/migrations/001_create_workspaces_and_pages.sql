-- Migration 001: Workspaces & Pages (Fase 1 - Notify)
-- Jalankan di Supabase SQL Editor atau via Supabase CLI (`supabase db push`).

create extension if not exists "pgcrypto";

-- 1. Tabel workspaces
create table if not exists public.workspaces (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users (id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now()
);

create index if not exists workspaces_owner_id_idx
  on public.workspaces (owner_id);

-- 2. Tabel pages (mendukung nested pages via parent_id & dokumen JSONB)
create table if not exists public.pages (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  parent_id uuid references public.pages (id) on delete set null,
  title text not null default 'Untitled',
  icon text,
  content jsonb not null default '{}'::jsonb,
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists pages_workspace_id_idx
  on public.pages (workspace_id);

create index if not exists pages_parent_id_idx
  on public.pages (parent_id);

-- 3. Auto-update updated_at pada tabel pages
create or replace function public.handle_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists set_pages_updated_at on public.pages;
create trigger set_pages_updated_at
  before update on public.pages
  for each row
  execute function public.handle_updated_at();

-- 4. Row Level Security (RLS)
alter table public.workspaces enable row level security;
alter table public.pages enable row level security;

-- Policies: workspaces (hanya pemilik yang dapat akses)
drop policy if exists "workspaces_select_own" on public.workspaces;
create policy "workspaces_select_own"
  on public.workspaces for select
  using (auth.uid() = owner_id);

drop policy if exists "workspaces_insert_own" on public.workspaces;
create policy "workspaces_insert_own"
  on public.workspaces for insert
  with check (auth.uid() = owner_id);

drop policy if exists "workspaces_update_own" on public.workspaces;
create policy "workspaces_update_own"
  on public.workspaces for update
  using (auth.uid() = owner_id)
  with check (auth.uid() = owner_id);

drop policy if exists "workspaces_delete_own" on public.workspaces;
create policy "workspaces_delete_own"
  on public.workspaces for delete
  using (auth.uid() = owner_id);

-- Policies: pages (hanya pemilik workspace yang dapat akses)
drop policy if exists "pages_select_own_workspace" on public.pages;
create policy "pages_select_own_workspace"
  on public.pages for select
  using (
    exists (
      select 1 from public.workspaces w
      where w.id = pages.workspace_id
        and w.owner_id = auth.uid()
    )
  );

drop policy if exists "pages_insert_own_workspace" on public.pages;
create policy "pages_insert_own_workspace"
  on public.pages for insert
  with check (
    exists (
      select 1 from public.workspaces w
      where w.id = pages.workspace_id
        and w.owner_id = auth.uid()
    )
  );

drop policy if exists "pages_update_own_workspace" on public.pages;
create policy "pages_update_own_workspace"
  on public.pages for update
  using (
    exists (
      select 1 from public.workspaces w
      where w.id = pages.workspace_id
        and w.owner_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.workspaces w
      where w.id = pages.workspace_id
        and w.owner_id = auth.uid()
    )
  );

drop policy if exists "pages_delete_own_workspace" on public.pages;
create policy "pages_delete_own_workspace"
  on public.pages for delete
  using (
    exists (
      select 1 from public.workspaces w
      where w.id = pages.workspace_id
        and w.owner_id = auth.uid()
    )
  );
