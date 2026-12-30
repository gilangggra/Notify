-- Migration 005: Supabase Storage Bucket & Policies untuk Gambar/Lampiran (Fase 3 - Notify)
-- Jalankan di Supabase SQL Editor (idempoten).

-- 1. Buat bucket `workspace-assets` (public read untuk URL gambar di editor,
--    penulisan dibatasi ketat via RLS ke anggota dengan hak edit).
insert into storage.buckets (id, name, public)
values ('workspace-assets', 'workspace-assets', true)
on conflict (id) do update set public = excluded.public;

-- 2. RLS Policies pada storage.objects
-- Path objek menggunakan format: `<workspace_id>/<uuid>.<ext>`

drop policy if exists "workspace_assets_public_read" on storage.objects;
create policy "workspace_assets_public_read"
  on storage.objects for select
  using (bucket_id = 'workspace-assets');

drop policy if exists "workspace_assets_editor_insert" on storage.objects;
create policy "workspace_assets_editor_insert"
  on storage.objects for insert
  with check (
    bucket_id = 'workspace-assets'
    and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    and public.can_edit_workspace(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists "workspace_assets_editor_update" on storage.objects;
create policy "workspace_assets_editor_update"
  on storage.objects for update
  using (
    bucket_id = 'workspace-assets'
    and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    and public.can_edit_workspace(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists "workspace_assets_editor_delete" on storage.objects;
create policy "workspace_assets_editor_delete"
  on storage.objects for delete
  using (
    bucket_id = 'workspace-assets'
    and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    and public.can_edit_workspace(((storage.foldername(name))[1])::uuid)
  );
