-- Migration 008: Workspace Q&A RAG dengan pgvector & Gemini Embeddings (Fase 4 - Step 4.4)
-- Jalankan di Supabase SQL Editor (idempoten).

-- 1. Aktifkan ekstensi pgvector
create extension if not exists vector;

-- 2. Tabel page_embeddings (vektor 768 dimensi sesuai Gemini text-embedding-004)
create table if not exists public.page_embeddings (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  page_id uuid not null references public.pages (id) on delete cascade,
  chunk_index integer not null default 0,
  content_text text not null,
  embedding vector(768) not null,
  updated_at timestamptz not null default now(),
  unique (page_id, chunk_index)
);

create index if not exists page_embeddings_workspace_id_idx
  on public.page_embeddings (workspace_id);

create index if not exists page_embeddings_hnsw_idx
  on public.page_embeddings using hnsw (embedding vector_cosine_ops);

-- 3. RLS Policies
alter table public.page_embeddings enable row level security;

drop policy if exists "page_embeddings_select_member" on public.page_embeddings;
create policy "page_embeddings_select_member"
  on public.page_embeddings for select
  using (public.is_workspace_member(workspace_id));

drop policy if exists "page_embeddings_write_editor" on public.page_embeddings;
create policy "page_embeddings_write_editor"
  on public.page_embeddings for all
  using (public.can_edit_workspace(workspace_id))
  with check (public.can_edit_workspace(workspace_id));

-- 4. RPC Pencarian Semantik Lintas Halaman Workspace
create or replace function public.match_workspace_pages(
  p_workspace_id uuid,
  p_query_embedding vector(768),
  p_match_count integer default 5
)
returns table (
  page_id uuid,
  page_title text,
  content_text text,
  similarity double precision
)
language sql
stable
security invoker
set search_path = public
as $$
  select
    pe.page_id,
    p.title as page_title,
    pe.content_text,
    1 - (pe.embedding <=> p_query_embedding) as similarity
  from public.page_embeddings pe
  inner join public.pages p on p.id = pe.page_id
  where pe.workspace_id = p_workspace_id
    and p.is_archived = false
    and public.is_workspace_member(p_workspace_id)
  order by pe.embedding <=> p_query_embedding
  limit greatest(1, least(coalesce(p_match_count, 5), 20));
$$;

grant execute on function public.match_workspace_pages(uuid, vector(768), integer) to authenticated;
