-- Migration 003: Multi-Workspace, Members & RBAC (Fase 3 - Notify)
-- Jalankan di Supabase SQL Editor atau via Supabase CLI (aman dijalankan ulang / idempoten).

-- 1. Tabel workspace_members
create table if not exists public.workspace_members (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  user_id uuid references auth.users (id) on delete cascade,
  email text not null,
  role text not null default 'editor'
    check (role in ('owner', 'admin', 'editor', 'viewer')),
  created_at timestamptz not null default now(),
  unique (workspace_id, email)
);

create index if not exists workspace_members_workspace_id_idx
  on public.workspace_members (workspace_id);

create index if not exists workspace_members_user_id_idx
  on public.workspace_members (user_id);

create unique index if not exists workspace_members_workspace_lower_email_uidx
  on public.workspace_members (workspace_id, lower(email));

-- 2. Backfill owner yang sudah ada sebelum migrasi 003 ke workspace_members
insert into public.workspace_members (workspace_id, user_id, email, role)
select
  w.id,
  w.owner_id,
  coalesce(u.email, ''),
  'owner'
from public.workspaces w
left join auth.users u on u.id = w.owner_id
on conflict (workspace_id, email) do nothing;

-- Hapus trigger lama jika sebelumnya terpasang: baris owner sekarang dikelola
-- oleh aplikasi agar ID lokal dan server konsisten tanpa bentrok unique(workspace_id, email).
drop trigger if exists on_workspace_created_add_owner on public.workspaces;
drop function if exists public.handle_new_workspace_owner();

-- 3. Fungsi helper SECURITY DEFINER untuk menghindari rekursi RLS
create or replace function public.user_workspace_role(ws_id uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select case
    when exists (
      select 1 from public.workspaces w
      where w.id = ws_id and w.owner_id = auth.uid()
    ) then 'owner'
    else (
      select wm.role
      from public.workspace_members wm
      where wm.workspace_id = ws_id
        and (
          wm.user_id = auth.uid()
          or lower(wm.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
        )
      limit 1
    )
  end;
$$;

create or replace function public.is_workspace_member(ws_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.user_workspace_role(ws_id) is not null;
$$;

create or replace function public.can_edit_workspace(ws_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.user_workspace_role(ws_id) in ('owner', 'admin', 'editor');
$$;

create or replace function public.is_workspace_admin(ws_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.user_workspace_role(ws_id) in ('owner', 'admin');
$$;

-- 4. Update RLS policies untuk kolaborasi berbasis peran (semua idempoten)
alter table public.workspace_members enable row level security;

-- workspace_members policies
drop policy if exists "workspace_members_select" on public.workspace_members;
create policy "workspace_members_select"
  on public.workspace_members for select
  using (public.is_workspace_member(workspace_id));

drop policy if exists "workspace_members_insert" on public.workspace_members;
create policy "workspace_members_insert"
  on public.workspace_members for insert
  with check (
    public.is_workspace_admin(workspace_id)
    and (
      role <> 'owner'
      or exists (
        select 1 from public.workspaces w
        where w.id = workspace_id
          and w.owner_id = auth.uid()
          and user_id = auth.uid()
      )
    )
  );

drop policy if exists "workspace_members_update" on public.workspace_members;
create policy "workspace_members_update"
  on public.workspace_members for update
  using (public.is_workspace_admin(workspace_id) and role <> 'owner')
  with check (public.is_workspace_admin(workspace_id) and role <> 'owner');

drop policy if exists "workspace_members_delete" on public.workspace_members;
create policy "workspace_members_delete"
  on public.workspace_members for delete
  using (public.is_workspace_admin(workspace_id) and role <> 'owner');

-- workspaces policies (member bisa melihat, admin/owner bisa ubah)
drop policy if exists "workspaces_select_own" on public.workspaces;
drop policy if exists "workspaces_select_member" on public.workspaces;
create policy "workspaces_select_member"
  on public.workspaces for select
  using (public.is_workspace_member(id));

drop policy if exists "workspaces_update_own" on public.workspaces;
drop policy if exists "workspaces_update_admin" on public.workspaces;
create policy "workspaces_update_admin"
  on public.workspaces for update
  using (public.is_workspace_admin(id))
  with check (public.is_workspace_admin(id));

-- Cegah admin mengubah owner_id untuk membajak kepemilikan workspace.
create or replace function public.prevent_workspace_owner_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.owner_id is distinct from old.owner_id
     and auth.uid() is not null
     and old.owner_id is distinct from auth.uid() then
    raise exception 'Only the workspace owner can transfer ownership';
  end if;
  return new;
end;
$$;

drop trigger if exists guard_workspaces_owner_change on public.workspaces;
create trigger guard_workspaces_owner_change
  before update on public.workspaces
  for each row
  execute function public.prevent_workspace_owner_change();

-- pages policies
drop policy if exists "pages_select_own_workspace" on public.pages;
drop policy if exists "pages_insert_own_workspace" on public.pages;
drop policy if exists "pages_update_own_workspace" on public.pages;
drop policy if exists "pages_delete_own_workspace" on public.pages;
drop policy if exists "pages_select_member" on public.pages;
drop policy if exists "pages_insert_editor" on public.pages;
drop policy if exists "pages_update_editor" on public.pages;
drop policy if exists "pages_delete_editor" on public.pages;

create policy "pages_select_member"
  on public.pages for select
  using (public.is_workspace_member(workspace_id));

create policy "pages_insert_editor"
  on public.pages for insert
  with check (public.can_edit_workspace(workspace_id));

create policy "pages_update_editor"
  on public.pages for update
  using (public.can_edit_workspace(workspace_id))
  with check (public.can_edit_workspace(workspace_id));

create policy "pages_delete_editor"
  on public.pages for delete
  using (public.can_edit_workspace(workspace_id));

-- databases, database_fields, database_rows policies
drop policy if exists "databases_all_own_workspace" on public.databases;
drop policy if exists "databases_select_member" on public.databases;
drop policy if exists "databases_write_editor" on public.databases;

create policy "databases_select_member"
  on public.databases for select
  using (public.is_workspace_member(workspace_id));

create policy "databases_write_editor"
  on public.databases for all
  using (public.can_edit_workspace(workspace_id))
  with check (public.can_edit_workspace(workspace_id));

drop policy if exists "database_fields_all_own_workspace" on public.database_fields;
drop policy if exists "database_fields_select_member" on public.database_fields;
drop policy if exists "database_fields_write_editor" on public.database_fields;

create policy "database_fields_select_member"
  on public.database_fields for select
  using (
    exists (
      select 1 from public.databases d
      where d.id = database_fields.database_id
        and public.is_workspace_member(d.workspace_id)
    )
  );

create policy "database_fields_write_editor"
  on public.database_fields for all
  using (
    exists (
      select 1 from public.databases d
      where d.id = database_fields.database_id
        and public.can_edit_workspace(d.workspace_id)
    )
  )
  with check (
    exists (
      select 1 from public.databases d
      where d.id = database_fields.database_id
        and public.can_edit_workspace(d.workspace_id)
    )
  );

drop policy if exists "database_rows_all_own_workspace" on public.database_rows;
drop policy if exists "database_rows_select_member" on public.database_rows;
drop policy if exists "database_rows_write_editor" on public.database_rows;

create policy "database_rows_select_member"
  on public.database_rows for select
  using (
    exists (
      select 1 from public.databases d
      where d.id = database_rows.database_id
        and public.is_workspace_member(d.workspace_id)
    )
  );

create policy "database_rows_write_editor"
  on public.database_rows for all
  using (
    exists (
      select 1 from public.databases d
      where d.id = database_rows.database_id
        and public.can_edit_workspace(d.workspace_id)
    )
  )
  with check (
    exists (
      select 1 from public.databases d
      where d.id = database_rows.database_id
        and public.can_edit_workspace(d.workspace_id)
    )
  );
