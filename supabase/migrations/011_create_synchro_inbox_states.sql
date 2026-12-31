-- Migration 011: Sinkronisasi status Inbox (read / bookmark / archive) lintas perangkat per-user
-- Jalankan di Supabase SQL Editor (idempoten).

create table if not exists public.synchro_inbox_states (
  user_id uuid not null references auth.users (id) on delete cascade,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  activity_id uuid not null references public.synchro_activity_logs (id) on delete cascade,
  is_read boolean not null default false,
  is_bookmarked boolean not null default false,
  is_archived boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (user_id, activity_id)
);

create index if not exists synchro_inbox_states_user_workspace_idx
  on public.synchro_inbox_states (user_id, workspace_id);

drop trigger if exists set_synchro_inbox_states_updated_at on public.synchro_inbox_states;
create trigger set_synchro_inbox_states_updated_at
  before update on public.synchro_inbox_states
  for each row
  execute function public.handle_updated_at();

-- Row Level Security: tiap pengguna hanya boleh membaca & mengubah status Inbox miliknya sendiri
-- pada workspace tempat ia menjadi anggota.
alter table public.synchro_inbox_states enable row level security;

drop policy if exists "synchro_inbox_states_select_self" on public.synchro_inbox_states;
create policy "synchro_inbox_states_select_self"
  on public.synchro_inbox_states for select
  using (
    auth.uid() = user_id
    and public.is_workspace_member(workspace_id)
  );

drop policy if exists "synchro_inbox_states_insert_self" on public.synchro_inbox_states;
create policy "synchro_inbox_states_insert_self"
  on public.synchro_inbox_states for insert
  with check (
    auth.uid() = user_id
    and public.is_workspace_member(workspace_id)
  );

drop policy if exists "synchro_inbox_states_update_self" on public.synchro_inbox_states;
create policy "synchro_inbox_states_update_self"
  on public.synchro_inbox_states for update
  using (
    auth.uid() = user_id
    and public.is_workspace_member(workspace_id)
  )
  with check (
    auth.uid() = user_id
    and public.is_workspace_member(workspace_id)
  );

drop policy if exists "synchro_inbox_states_delete_self" on public.synchro_inbox_states;
create policy "synchro_inbox_states_delete_self"
  on public.synchro_inbox_states for delete
  using (
    auth.uid() = user_id
    and public.is_workspace_member(workspace_id)
  );

-- Aktifkan Realtime & REPLICA IDENTITY FULL agar perubahan status Inbox antar perangkat langsung live
alter table public.synchro_inbox_states replica identity full;

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'synchro_inbox_states'
  ) then
    alter publication supabase_realtime add table public.synchro_inbox_states;
  end if;
end $$;
