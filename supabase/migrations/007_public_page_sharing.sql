-- Migration 007: Share Link Halaman Publik (Read-Only) (Fase 3 - Step 3.5)
-- Jalankan di Supabase SQL Editor (idempoten).

alter table public.pages
  add column if not exists is_public boolean not null default false,
  add column if not exists share_token text;

create unique index if not exists pages_share_token_idx
  on public.pages (share_token)
  where share_token is not null;

-- RPC aman untuk mengambil satu halaman publik berdasarkan share_token.
-- Menggunakan SECURITY DEFINER agar user anonim/eksternal tidak perlu policy SELECT
-- terbuka ke seluruh tabel pages, dan hanya bisa melihat halaman yang token-nya diketahui.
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
set search_path = public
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

grant execute on function public.get_shared_page(text) to anon, authenticated;
