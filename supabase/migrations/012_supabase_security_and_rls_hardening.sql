-- Migration 012: Hardening Security, RLS Performance & Foreign Key Indexes (Notify)
-- Menyelesaikan temuan Supabase Security & Performance Advisors secara idempoten:
--   1. Mengunci search_path pada public.handle_updated_at() (0011)
--   2. Memindahkan 4 fungsi helper SECURITY DEFINER ke skema non-exposed `private` (0028, 0029)
--   3. Membungkus auth.uid() -> (select auth.uid()) di seluruh RLS policy (0003)
--   4. Memisahkan policy write (INSERT/UPDATE/DELETE) dari SELECT agar tidak tumpang tindih (0006)
--   5. Menambahkan 8 covering index untuk foreign key yang belum terindeks (0001)

-- ============================================================================
-- 1. Kunci search_path pada fungsi trigger handle_updated_at
-- ============================================================================
create or replace function public.handle_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- Pastikan public.get_shared_page juga mengunci search_path = ''
-- (Tetap di skema public karena sengaja dipanggil untuk halaman publik via share_token)
create or replace function public.get_shared_page(p_token text)
returns table (
  id uuid,
  workspace_id uuid,
  parent_id uuid,
  title text,
  icon text,
  content jsonb,
  is_public boolean,
  share_token text,
  created_at timestamptz,
  updated_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    p.id,
    p.workspace_id,
    p.parent_id,
    p.title,
    p.icon,
    p.content,
    p.is_public,
    p.share_token,
    p.created_at,
    p.updated_at
  from public.pages p
  where p.share_token = p_token
    and p.is_public = true
    and p.is_archived = false
  limit 1;
$$;

-- ============================================================================
-- 2. Skema `private` (tidak diekspos ke PostgREST) untuk fungsi helper RLS
-- ============================================================================
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated, service_role;

create or replace function private.user_workspace_role(ws_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when exists (
      select 1 from public.workspaces w
      where w.id = ws_id and w.owner_id = (select auth.uid())
    ) then 'owner'
    else (
      select wm.role
      from public.workspace_members wm
      where wm.workspace_id = ws_id
        and (
          wm.user_id = (select auth.uid())
          or lower(wm.email) = lower(coalesce((select auth.jwt()) ->> 'email', ''))
        )
      limit 1
    )
  end;
$$;

create or replace function private.is_workspace_member(ws_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.user_workspace_role(ws_id) is not null;
$$;

create or replace function private.can_edit_workspace(ws_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.user_workspace_role(ws_id) in ('owner', 'admin', 'editor');
$$;

create or replace function private.is_workspace_admin(ws_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.user_workspace_role(ws_id) in ('owner', 'admin');
$$;

revoke all on function private.user_workspace_role(uuid) from public, anon;
revoke all on function private.is_workspace_member(uuid) from public, anon;
revoke all on function private.can_edit_workspace(uuid) from public, anon;
revoke all on function private.is_workspace_admin(uuid) from public, anon;

grant execute on function private.user_workspace_role(uuid) to authenticated, service_role;
grant execute on function private.is_workspace_member(uuid) to authenticated, service_role;
grant execute on function private.can_edit_workspace(uuid) to authenticated, service_role;
grant execute on function private.is_workspace_admin(uuid) to authenticated, service_role;

-- ============================================================================
-- 3. Perbarui seluruh RLS policy agar:
--    - Memakai `to authenticated` dan helper `private.*`
--    - Membungkus `auth.uid()` -> `(select auth.uid())` (initplan optimization)
--    - Memisahkan policy SELECT vs INSERT/UPDATE/DELETE (zero permissive overlap)
-- ============================================================================

-- 3a. workspaces
drop policy if exists "workspaces_select_member" on public.workspaces;
create policy "workspaces_select_member"
  on public.workspaces for select
  to authenticated
  using (private.is_workspace_member(id));

drop policy if exists "workspaces_insert_own" on public.workspaces;
create policy "workspaces_insert_own"
  on public.workspaces for insert
  to authenticated
  with check ((select auth.uid()) = owner_id);

drop policy if exists "workspaces_update_admin" on public.workspaces;
create policy "workspaces_update_admin"
  on public.workspaces for update
  to authenticated
  using (private.is_workspace_admin(id))
  with check (private.is_workspace_admin(id));

drop policy if exists "workspaces_delete_own" on public.workspaces;
create policy "workspaces_delete_own"
  on public.workspaces for delete
  to authenticated
  using ((select auth.uid()) = owner_id);

-- 3b. workspace_members
drop policy if exists "workspace_members_select" on public.workspace_members;
create policy "workspace_members_select"
  on public.workspace_members for select
  to authenticated
  using (private.is_workspace_member(workspace_id));

drop policy if exists "workspace_members_insert" on public.workspace_members;
create policy "workspace_members_insert"
  on public.workspace_members for insert
  to authenticated
  with check (
    private.is_workspace_admin(workspace_id)
    and (
      role <> 'owner'
      or exists (
        select 1 from public.workspaces w
        where w.id = workspace_members.workspace_id
          and w.owner_id = (select auth.uid())
          and workspace_members.user_id = (select auth.uid())
      )
    )
  );

drop policy if exists "workspace_members_update" on public.workspace_members;
create policy "workspace_members_update"
  on public.workspace_members for update
  to authenticated
  using (private.is_workspace_admin(workspace_id) and role <> 'owner')
  with check (private.is_workspace_admin(workspace_id) and role <> 'owner');

drop policy if exists "workspace_members_delete" on public.workspace_members;
create policy "workspace_members_delete"
  on public.workspace_members for delete
  to authenticated
  using (private.is_workspace_admin(workspace_id) and role <> 'owner');

-- 3c. pages
drop policy if exists "pages_select_member" on public.pages;
create policy "pages_select_member"
  on public.pages for select
  to authenticated
  using (private.is_workspace_member(workspace_id));

drop policy if exists "pages_insert_editor" on public.pages;
create policy "pages_insert_editor"
  on public.pages for insert
  to authenticated
  with check (private.can_edit_workspace(workspace_id));

drop policy if exists "pages_update_editor" on public.pages;
create policy "pages_update_editor"
  on public.pages for update
  to authenticated
  using (private.can_edit_workspace(workspace_id))
  with check (private.can_edit_workspace(workspace_id));

drop policy if exists "pages_delete_editor" on public.pages;
create policy "pages_delete_editor"
  on public.pages for delete
  to authenticated
  using (private.can_edit_workspace(workspace_id));

-- 3d. Tabel workspace-scoped dengan policy SELECT + INSERT/UPDATE/DELETE terpisah
do $$
declare
  tbl text;
begin
  foreach tbl in array array[
    'databases',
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
    execute format('drop policy if exists "%s_write_editor" on public.%I', tbl, tbl);
    execute format('drop policy if exists "%s_insert_editor" on public.%I', tbl, tbl);
    execute format('drop policy if exists "%s_update_editor" on public.%I', tbl, tbl);
    execute format('drop policy if exists "%s_delete_editor" on public.%I', tbl, tbl);

    execute format(
      'create policy "%s_select_member" on public.%I for select to authenticated using (private.is_workspace_member(workspace_id))',
      tbl, tbl
    );
    execute format(
      'create policy "%s_insert_editor" on public.%I for insert to authenticated with check (private.can_edit_workspace(workspace_id))',
      tbl, tbl
    );
    execute format(
      'create policy "%s_update_editor" on public.%I for update to authenticated using (private.can_edit_workspace(workspace_id)) with check (private.can_edit_workspace(workspace_id))',
      tbl, tbl
    );
    execute format(
      'create policy "%s_delete_editor" on public.%I for delete to authenticated using (private.can_edit_workspace(workspace_id))',
      tbl, tbl
    );
  end loop;
end $$;

-- 3e. database_fields & database_rows (relasi via databases.workspace_id)
do $$
declare
  tbl text;
begin
  foreach tbl in array array['database_fields', 'database_rows']
  loop
    execute format('drop policy if exists "%s_select_member" on public.%I', tbl, tbl);
    execute format('drop policy if exists "%s_write_editor" on public.%I', tbl, tbl);
    execute format('drop policy if exists "%s_insert_editor" on public.%I', tbl, tbl);
    execute format('drop policy if exists "%s_update_editor" on public.%I', tbl, tbl);
    execute format('drop policy if exists "%s_delete_editor" on public.%I', tbl, tbl);

    execute format(
      'create policy "%s_select_member" on public.%I for select to authenticated using (exists (select 1 from public.databases d where d.id = %I.database_id and private.is_workspace_member(d.workspace_id)))',
      tbl, tbl, tbl
    );
    execute format(
      'create policy "%s_insert_editor" on public.%I for insert to authenticated with check (exists (select 1 from public.databases d where d.id = %I.database_id and private.can_edit_workspace(d.workspace_id)))',
      tbl, tbl, tbl
    );
    execute format(
      'create policy "%s_update_editor" on public.%I for update to authenticated using (exists (select 1 from public.databases d where d.id = %I.database_id and private.can_edit_workspace(d.workspace_id))) with check (exists (select 1 from public.databases d where d.id = %I.database_id and private.can_edit_workspace(d.workspace_id)))',
      tbl, tbl, tbl, tbl
    );
    execute format(
      'create policy "%s_delete_editor" on public.%I for delete to authenticated using (exists (select 1 from public.databases d where d.id = %I.database_id and private.can_edit_workspace(d.workspace_id)))',
      tbl, tbl, tbl
    );
  end loop;
end $$;

-- 3f. page_comments & page_versions (relasi via pages.workspace_id)
do $$
declare
  tbl text;
begin
  foreach tbl in array array['page_comments', 'page_versions']
  loop
    execute format('drop policy if exists "%s_select_member" on public.%I', tbl, tbl);
    execute format('drop policy if exists "%s_write_editor" on public.%I', tbl, tbl);
    execute format('drop policy if exists "%s_insert_editor" on public.%I', tbl, tbl);
    execute format('drop policy if exists "%s_update_editor" on public.%I', tbl, tbl);
    execute format('drop policy if exists "%s_delete_editor" on public.%I', tbl, tbl);

    execute format(
      'create policy "%s_select_member" on public.%I for select to authenticated using (exists (select 1 from public.pages p where p.id = %I.page_id and private.is_workspace_member(p.workspace_id)))',
      tbl, tbl, tbl
    );
    execute format(
      'create policy "%s_insert_editor" on public.%I for insert to authenticated with check (exists (select 1 from public.pages p where p.id = %I.page_id and private.can_edit_workspace(p.workspace_id)))',
      tbl, tbl, tbl
    );
    execute format(
      'create policy "%s_update_editor" on public.%I for update to authenticated using (exists (select 1 from public.pages p where p.id = %I.page_id and private.can_edit_workspace(p.workspace_id))) with check (exists (select 1 from public.pages p where p.id = %I.page_id and private.can_edit_workspace(p.workspace_id)))',
      tbl, tbl, tbl, tbl
    );
    execute format(
      'create policy "%s_delete_editor" on public.%I for delete to authenticated using (exists (select 1 from public.pages p where p.id = %I.page_id and private.can_edit_workspace(p.workspace_id)))',
      tbl, tbl, tbl
    );
  end loop;
end $$;

-- 3g. synchro_comment_likes (initplan optimization)
drop policy if exists "synchro_comment_likes_select_member" on public.synchro_comment_likes;
create policy "synchro_comment_likes_select_member"
  on public.synchro_comment_likes for select
  to authenticated
  using (private.is_workspace_member(workspace_id));

drop policy if exists "synchro_comment_likes_insert_self" on public.synchro_comment_likes;
create policy "synchro_comment_likes_insert_self"
  on public.synchro_comment_likes for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and private.is_workspace_member(workspace_id)
  );

drop policy if exists "synchro_comment_likes_delete_self" on public.synchro_comment_likes;
create policy "synchro_comment_likes_delete_self"
  on public.synchro_comment_likes for delete
  to authenticated
  using (
    (select auth.uid()) = user_id
    and private.is_workspace_member(workspace_id)
  );

-- 3h. synchro_inbox_states (initplan optimization)
drop policy if exists "synchro_inbox_states_select_self" on public.synchro_inbox_states;
create policy "synchro_inbox_states_select_self"
  on public.synchro_inbox_states for select
  to authenticated
  using (
    (select auth.uid()) = user_id
    and private.is_workspace_member(workspace_id)
  );

drop policy if exists "synchro_inbox_states_insert_self" on public.synchro_inbox_states;
create policy "synchro_inbox_states_insert_self"
  on public.synchro_inbox_states for insert
  to authenticated
  with check (
    (select auth.uid()) = user_id
    and private.is_workspace_member(workspace_id)
  );

drop policy if exists "synchro_inbox_states_update_self" on public.synchro_inbox_states;
create policy "synchro_inbox_states_update_self"
  on public.synchro_inbox_states for update
  to authenticated
  using (
    (select auth.uid()) = user_id
    and private.is_workspace_member(workspace_id)
  )
  with check (
    (select auth.uid()) = user_id
    and private.is_workspace_member(workspace_id)
  );

drop policy if exists "synchro_inbox_states_delete_self" on public.synchro_inbox_states;
create policy "synchro_inbox_states_delete_self"
  on public.synchro_inbox_states for delete
  to authenticated
  using (
    (select auth.uid()) = user_id
    and private.is_workspace_member(workspace_id)
  );

-- 3i. page_embeddings (jika tabel sudah dimigrasi)
do $$
begin
  if to_regclass('public.page_embeddings') is not null then
    execute 'drop policy if exists "page_embeddings_select_member" on public.page_embeddings';
    execute 'drop policy if exists "page_embeddings_write_editor" on public.page_embeddings';
    execute 'drop policy if exists "page_embeddings_insert_editor" on public.page_embeddings';
    execute 'drop policy if exists "page_embeddings_update_editor" on public.page_embeddings';
    execute 'drop policy if exists "page_embeddings_delete_editor" on public.page_embeddings';

    execute 'create policy "page_embeddings_select_member" on public.page_embeddings for select to authenticated using (private.is_workspace_member(workspace_id))';
    execute 'create policy "page_embeddings_insert_editor" on public.page_embeddings for insert to authenticated with check (private.can_edit_workspace(workspace_id))';
    execute 'create policy "page_embeddings_update_editor" on public.page_embeddings for update to authenticated using (private.can_edit_workspace(workspace_id)) with check (private.can_edit_workspace(workspace_id))';
    execute 'create policy "page_embeddings_delete_editor" on public.page_embeddings for delete to authenticated using (private.can_edit_workspace(workspace_id))';
  end if;
end $$;

-- 3j. storage.objects (bucket workspace-assets -> arahkan ke private.can_edit_workspace)
drop policy if exists "workspace_assets_editor_insert" on storage.objects;
create policy "workspace_assets_editor_insert"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'workspace-assets'
    and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
    and private.can_edit_workspace(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists "workspace_assets_editor_update" on storage.objects;
create policy "workspace_assets_editor_update"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'workspace-assets'
    and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
    and private.can_edit_workspace(((storage.foldername(name))[1])::uuid)
  )
  with check (
    bucket_id = 'workspace-assets'
    and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
    and private.can_edit_workspace(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists "workspace_assets_editor_delete" on storage.objects;
create policy "workspace_assets_editor_delete"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'workspace-assets'
    and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
    and private.can_edit_workspace(((storage.foldername(name))[1])::uuid)
  );

-- ============================================================================
-- 4. Hapus 4 fungsi helper SECURITY DEFINER lama dari skema `public`
--    (Seluruh policy sudah dipindahkan ke skema `private` yang tidak diekspos)
-- ============================================================================
drop function if exists public.can_edit_workspace(uuid);
drop function if exists public.is_workspace_admin(uuid);
drop function if exists public.is_workspace_member(uuid);
drop function if exists public.user_workspace_role(uuid);

-- ============================================================================
-- 5. Tambahkan 8 covering index untuk foreign key yang belum terindeks (0001)
-- ============================================================================
create index if not exists databases_page_id_idx
  on public.databases (page_id);

create index if not exists page_comments_author_id_idx
  on public.page_comments (author_id);

create index if not exists synchro_attachments_workspace_id_idx
  on public.synchro_attachments (workspace_id);

create index if not exists synchro_comment_likes_user_id_idx
  on public.synchro_comment_likes (user_id);

create index if not exists synchro_inbox_states_activity_id_idx
  on public.synchro_inbox_states (activity_id);

create index if not exists synchro_inbox_states_workspace_id_idx
  on public.synchro_inbox_states (workspace_id);

create index if not exists synchro_subtasks_workspace_id_idx
  on public.synchro_subtasks (workspace_id);

create index if not exists synchro_task_comments_parent_comment_id_idx
  on public.synchro_task_comments (parent_comment_id);
