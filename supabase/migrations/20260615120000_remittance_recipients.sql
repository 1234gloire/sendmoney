-- Carnet de bénéficiaires : destinataires enregistrés par l'utilisateur pour
-- réutilisation rapide lors d'un nouvel envoi.

create table if not exists public.remittance_recipients (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users (id) on delete cascade,
  first_name text not null,
  last_name text,
  phone text not null,            -- MSISDN (indicatif inclus)
  provider text not null,         -- ex MTN_MOMO_COG / ORANGE_SEN
  country text not null,          -- ISO3 du bénéficiaire (ex COG, SEN)
  last_used_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Un même propriétaire ne duplique pas un (numéro + opérateur)
  constraint uq_recipient_owner_phone unique (owner_id, phone, provider)
);

alter table public.remittance_recipients enable row level security;

create index if not exists idx_recipients_owner
  on public.remittance_recipients (owner_id, last_used_at desc nulls last, created_at desc);

-- L'utilisateur gère uniquement ses propres bénéficiaires.
drop policy if exists recipients_select_own on public.remittance_recipients;
create policy recipients_select_own
  on public.remittance_recipients for select
  to authenticated
  using (auth.uid() = owner_id);

drop policy if exists recipients_insert_own on public.remittance_recipients;
create policy recipients_insert_own
  on public.remittance_recipients for insert
  to authenticated
  with check (auth.uid() = owner_id);

drop policy if exists recipients_update_own on public.remittance_recipients;
create policy recipients_update_own
  on public.remittance_recipients for update
  to authenticated
  using (auth.uid() = owner_id)
  with check (auth.uid() = owner_id);

drop policy if exists recipients_delete_own on public.remittance_recipients;
create policy recipients_delete_own
  on public.remittance_recipients for delete
  to authenticated
  using (auth.uid() = owner_id);

-- Enregistre (ou met à jour) un bénéficiaire et marque sa dernière utilisation.
-- Appelé après un envoi réussi pour alimenter le carnet automatiquement.
create or replace function public.upsert_remittance_recipient(
  p_first_name text,
  p_last_name text,
  p_phone text,
  p_provider text,
  p_country text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_owner uuid := auth.uid();
  v_id uuid;
begin
  if v_owner is null then
    raise exception 'Session invalide';
  end if;
  if coalesce(trim(p_phone), '') = '' or coalesce(trim(p_provider), '') = '' then
    raise exception 'Numéro et opérateur requis';
  end if;

  insert into public.remittance_recipients (
    owner_id, first_name, last_name, phone, provider, country, last_used_at
  ) values (
    v_owner, trim(p_first_name), nullif(trim(coalesce(p_last_name, '')), ''),
    trim(p_phone), trim(p_provider), trim(p_country), now()
  )
  on conflict (owner_id, phone, provider) do update
     set first_name = excluded.first_name,
         last_name = excluded.last_name,
         country = excluded.country,
         last_used_at = now(),
         updated_at = now()
  returning id into v_id;

  return jsonb_build_object('success', true, 'id', v_id);
end;
$$;

revoke all on function public.upsert_remittance_recipient(text, text, text, text, text) from public;
grant execute on function public.upsert_remittance_recipient(text, text, text, text, text) to authenticated;
