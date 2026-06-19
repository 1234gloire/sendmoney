-- Masquage utilisateur des transferts récents.
-- Le transfert reste conservé dans public.remittances pour la conformité,
-- l'audit et le support ; cette table ne contrôle que sa visibilité côté client.

create table if not exists public.remittance_hidden_items (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  remittance_id uuid not null references public.remittances (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, remittance_id)
);

alter table public.remittance_hidden_items enable row level security;

create index if not exists idx_remittance_hidden_items_user
  on public.remittance_hidden_items (user_id, created_at desc);

drop policy if exists remittance_hidden_select_own
  on public.remittance_hidden_items;
create policy remittance_hidden_select_own
  on public.remittance_hidden_items for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists remittance_hidden_insert_own
  on public.remittance_hidden_items;
create policy remittance_hidden_insert_own
  on public.remittance_hidden_items for insert
  to authenticated
  with check (
    auth.uid() = user_id
    and exists (
      select 1
      from public.remittances r
      where r.id = remittance_id
        and r.sender_id = auth.uid()
    )
  );

drop policy if exists remittance_hidden_delete_own
  on public.remittance_hidden_items;
create policy remittance_hidden_delete_own
  on public.remittance_hidden_items for delete
  to authenticated
  using (auth.uid() = user_id);
