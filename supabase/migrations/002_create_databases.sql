-- Migration 002: Relational Databases, Fields & Rows (Fase 2 - Notify)
-- Jalankan di Supabase SQL Editor atau via Supabase CLI.

-- 1. Tabel databases
create table if not exists public.databases (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  page_id uuid references public.pages (id) on delete set null,
  title text not null default 'Untitled Database',
  icon text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists databases_workspace_id_idx
  on public.databases (workspace_id);

-- 2. Tabel database_fields (kolom/properti dinamis)
create table if not exists public.database_fields (
  id uuid primary key default gen_random_uuid(),
  database_id uuid not null references public.databases (id) on delete cascade,
  name text not null,
  field_type text not null,
  options jsonb not null default '[]'::jsonb,
  position integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists database_fields_database_id_idx
  on public.database_fields (database_id);

-- 3. Tabel database_rows (baris data dengan nilai sel JSONB)
create table if not exists public.database_rows (
  id uuid primary key default gen_random_uuid(),
  database_id uuid not null references public.databases (id) on delete cascade,
  cells jsonb not null default '{}'::jsonb,
  position integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists database_rows_database_id_idx
  on public.database_rows (database_id);

-- 4. Auto-update updated_at triggers
drop trigger if exists set_databases_updated_at on public.databases;
create trigger set_databases_updated_at
  before update on public.databases
  for each row
  execute function public.handle_updated_at();

drop trigger if exists set_database_fields_updated_at on public.database_fields;
create trigger set_database_fields_updated_at
  before update on public.database_fields
  for each row
  execute function public.handle_updated_at();

drop trigger if exists set_database_rows_updated_at on public.database_rows;
create trigger set_database_rows_updated_at
  before update on public.database_rows
  for each row
  execute function public.handle_updated_at();

-- 5. Row Level Security (RLS)
alter table public.databases enable row level security;
alter table public.database_fields enable row level security;
alter table public.database_rows enable row level security;

-- Policies: databases
drop policy if exists "databases_all_own_workspace" on public.databases;
create policy "databases_all_own_workspace"
  on public.databases for all
  using (
    exists (
      select 1 from public.workspaces w
      where w.id = databases.workspace_id
        and w.owner_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.workspaces w
      where w.id = databases.workspace_id
        and w.owner_id = auth.uid()
    )
  );

-- Policies: database_fields
drop policy if exists "database_fields_all_own_workspace" on public.database_fields;
create policy "database_fields_all_own_workspace"
  on public.database_fields for all
  using (
    exists (
      select 1 from public.databases d
      join public.workspaces w on w.id = d.workspace_id
      where d.id = database_fields.database_id
        and w.owner_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.databases d
      join public.workspaces w on w.id = d.workspace_id
      where d.id = database_fields.database_id
        and w.owner_id = auth.uid()
    )
  );

-- Policies: database_rows
drop policy if exists "database_rows_all_own_workspace" on public.database_rows;
create policy "database_rows_all_own_workspace"
  on public.database_rows for all
  using (
    exists (
      select 1 from public.databases d
      join public.workspaces w on w.id = d.workspace_id
      where d.id = database_rows.database_id
        and w.owner_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.databases d
      join public.workspaces w on w.id = d.workspace_id
      where d.id = database_rows.database_id
        and w.owner_id = auth.uid()
    )
  );
