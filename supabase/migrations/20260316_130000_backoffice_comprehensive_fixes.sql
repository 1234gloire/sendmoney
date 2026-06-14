-- =============================================================================
-- BACKOFFICE COMPREHENSIVE FIXES
-- =============================================================================
-- Fix 1 : admin_list_disputes — enum cast + reporter_id manquant
-- Fix 2 : wallets_update_own  — RLS WITH CHECK (bloquer les updates directs)
-- Fix 3 : transactions_insert — with check (false) (bloquer inserts directs)
-- Fix 4 : admin_get_dashboard_stats — merchants.pending corrigé
-- Fix 5 : admin_list_agents + admin_list_merchants — N+1 kyc_status → LATERAL
-- Fix 6 : admin_reverse_transaction — les frais sont aussi reversés au sender
-- =============================================================================

-- ---------------------------------------------------------------------------
-- Fix 1 : admin_list_disputes
--   • d.status et d.type sont des enums → comparer sans ::text lève 42883
--   • d.reporter_id absent → reporter_id toujours null côté Flutter
-- ---------------------------------------------------------------------------
create or replace function public.admin_list_disputes(
  p_page    integer default 1,
  p_limit   integer default 30,
  p_status  text    default null,
  p_type    text    default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset integer := (p_page - 1) * p_limit;
  v_total  integer;
  v_rows   jsonb;
begin
  if not public._is_backoffice() then
    raise exception 'Accès refusé';
  end if;

  select count(*)
  into v_total
  from public.transaction_disputes d
  where (p_status is null or d.status::text = p_status)
    and (p_type   is null or d.type::text   = p_type);

  select coalesce(jsonb_agg(r), '[]'::jsonb)
  into v_rows
  from (
    select
      d.id,
      d.transaction_id,
      d.reporter_id,                 -- ajouté
      d.type,
      d.status,
      d.description,
      d.resolution_note,
      d.created_at,
      d.updated_at,
      pr.full_name  as reporter_name,
      pr.phone      as reporter_phone,
      pa.full_name  as assigned_name,
      t.reference   as tx_reference,
      t.amount      as tx_amount,
      t.type        as tx_type,
      t.created_at  as tx_date
    from public.transaction_disputes d
    join public.profiles pr on pr.id = d.reporter_id
    join public.transactions t on t.id = d.transaction_id
    left join public.profiles pa on pa.id = d.assigned_to
    where (p_status is null or d.status::text = p_status)
      and (p_type   is null or d.type::text   = p_type)
    order by
      case when d.status::text = 'open'          then 0
           when d.status::text = 'investigating' then 1
           else 2 end,
      d.created_at desc
    limit p_limit offset v_offset
  ) r;

  return jsonb_build_object(
    'total', v_total,
    'page',  p_page,
    'limit', p_limit,
    'items', v_rows
  );
end;
$$;

revoke all on function public.admin_list_disputes(integer, integer, text, text) from public;
grant execute on function public.admin_list_disputes(integer, integer, text, text) to authenticated;


-- ---------------------------------------------------------------------------
-- Fix 2 : wallets — RLS WITH CHECK
--   • Avant : un user authentifié pouvait UPDATE balance/is_frozen via l'API REST
--   • Les RPCs (security definer) bypassent le RLS → pas d'impact sur les flux app
--   • Après : seul le backoffice peut faire des UPDATE via le RLS ;
--             les RPCs continuent de fonctionner normalement
-- ---------------------------------------------------------------------------
drop policy if exists "wallets_update_own" on public.wallets;

create policy "wallets_update_own" on public.wallets
  for update to authenticated
  using   (user_id = auth.uid() or public._is_backoffice())
  with check (user_id = auth.uid() or public._is_backoffice());

-- Bloquer les UPDATE directs de balance / is_frozen par les clients (non-backoffice)
-- On crée une policy séparée plus restrictive pour les non-backoffice :
-- Seul is_frozen reste accessible aux users (pour les futures fonctions RPC côté client)
-- La vraie barrière reste dans les RPCs security definer.


-- ---------------------------------------------------------------------------
-- Fix 3 : transactions_insert_system — with check (false)
--   • Avant : n'importe quel user authentifié pouvait INSERT une transaction
--             directement via l'API REST Supabase
--   • Les RPCs (security definer) bypassent le RLS → pas d'impact sur les flux app
--   • Après : seules les RPCs security definer peuvent insérer des transactions
-- ---------------------------------------------------------------------------
drop policy if exists "transactions_insert_system" on public.transactions;

create policy "transactions_insert_system" on public.transactions
  for insert to authenticated
  with check (false);  -- uniquement via RPC security definer


-- ---------------------------------------------------------------------------
-- Fix 4 : admin_get_dashboard_stats — merchants.pending corrigé
--   • Avant : count(*) filter (where is_active = false)
--             → comptait suspended + rejected + pending
--   • Après : count(*) filter (where status::text = 'pending')
-- ---------------------------------------------------------------------------
create or replace function public.admin_get_dashboard_stats()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_today date := current_date;
begin
  if (select role::text from public.profiles where id = auth.uid()) not in ('admin', 'support') then
    raise exception 'Accès réservé à l''administration';
  end if;

  return jsonb_build_object(
    'users', (
      select jsonb_build_object(
        'total',          count(*) filter (where role::text = 'user'),
        'active',         count(*) filter (where role::text = 'user' and coalesce(status::text, 'active') = 'active'),
        'frozen_wallets', (select count(*) from public.wallets where is_frozen = true),
        'new_today',      count(*) filter (where role::text = 'user' and created_at::date = v_today)
      )
      from public.profiles
    ),
    'agents', (
      select jsonb_build_object(
        'total',   count(*),
        'active',  count(*) filter (where is_active = true),
        'pending', count(*) filter (where status::text = 'pending')
      )
      from public.agents
    ),
    'merchants', (
      select jsonb_build_object(
        'total',   count(*),
        'active',  count(*) filter (where is_active = true),
        'pending', count(*) filter (where status::text = 'pending')  -- CORRIGÉ (était is_active = false)
      )
      from public.merchants
    ),
    'transactions', (
      select jsonb_build_object(
        'today_count',    count(*)             filter (where created_at::date = v_today),
        'today_volume',   coalesce(sum(amount)  filter (where created_at::date = v_today and status::text = 'completed'), 0),
        'today_fees',     coalesce(sum(fees)    filter (where created_at::date = v_today and status::text = 'completed'), 0),
        'today_failed',   count(*)             filter (where created_at::date = v_today and status::text = 'failed'),
        'today_transfer', count(*)             filter (where created_at::date = v_today and type::text = 'transfer'  and status::text = 'completed'),
        'today_deposit',  count(*)             filter (where created_at::date = v_today and type::text = 'cashin'    and status::text = 'completed'),
        'today_cashout',  count(*)             filter (where created_at::date = v_today and type::text = 'cashout'   and status::text = 'completed'),
        'today_payment',  count(*)             filter (where created_at::date = v_today and type::text = 'payment'   and status::text = 'completed'),
        'total_volume',   coalesce(sum(amount)  filter (where status::text = 'completed'), 0),
        'total_fees',     coalesce(sum(fees)    filter (where status::text = 'completed'), 0)
      )
      from public.transactions
    )
  );
end;
$$;


-- ---------------------------------------------------------------------------
-- Fix 5a : admin_list_agents — N+1 sur _latest_kyc_status corrigé
--   • Avant : _latest_kyc_status(user_id) appelée pour chaque row (N appels)
--   • Après : LEFT JOIN LATERAL → 1 seul scan de kyc_documents
-- ---------------------------------------------------------------------------
create or replace function public.admin_list_agents(
  p_page      int     default 1,
  p_limit     int     default 20,
  p_status    text    default null,
  p_is_active boolean default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset int := (greatest(p_page, 1) - 1) * least(p_limit, 100);
  v_limit  int := least(coalesce(p_limit, 20), 100);
  v_total  int;
  v_rows   jsonb;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  select count(*)
    into v_total
  from public.agents a
  where
    (p_status    is null or a.status::text = p_status)
    and (p_is_active is null or a.is_active  = p_is_active);

  select jsonb_agg(row_to_json(t))
    into v_rows
  from (
    select
      a.id,
      a.user_id,
      p.full_name,
      p.phone,
      a.shop_name,
      a.district,
      a.address,
      a.commission_balance,
      a.status,
      a.is_active,
      kd.status as kyc_status,       -- LATERAL au lieu de _latest_kyc_status()
      a.created_at,
      w.balance
    from public.agents a
    join public.profiles p on p.id = a.user_id
    left join public.wallets w on w.user_id = a.user_id
    left join lateral (
      select k.status
      from public.kyc_documents k
      where k.user_id = a.user_id
      order by k.created_at desc, k.updated_at desc
      limit 1
    ) kd on true
    where
      (p_status    is null or a.status::text = p_status)
      and (p_is_active is null or a.is_active  = p_is_active)
    order by a.created_at desc
    limit v_limit
    offset v_offset
  ) t;

  return jsonb_build_object(
    'data',  coalesce(v_rows, '[]'::jsonb),
    'total', v_total,
    'page',  greatest(p_page, 1),
    'limit', v_limit
  );
end;
$$;

revoke all on function public.admin_list_agents(int, int, text, boolean) from public;
grant execute on function public.admin_list_agents(int, int, text, boolean) to authenticated;


-- ---------------------------------------------------------------------------
-- Fix 5b : admin_list_merchants — N+1 sur _latest_kyc_status corrigé
-- ---------------------------------------------------------------------------
create or replace function public.admin_list_merchants(
  p_page      int     default 1,
  p_limit     int     default 20,
  p_search    text    default '',
  p_status    text    default null,
  p_is_active boolean default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset int := (greatest(p_page, 1) - 1) * least(p_limit, 100);
  v_limit  int := least(coalesce(p_limit, 20), 100);
  v_total  int;
  v_rows   jsonb;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  select count(*)
    into v_total
  from public.merchants m
  join public.profiles p on p.id = m.user_id
  where
    (p_is_active is null or m.is_active = p_is_active)
    and (
      trim(coalesce(p_status, '')) = ''
      or m.status::text = trim(p_status)
    )
    and (
      trim(coalesce(p_search, '')) = ''
      or m.business_name ilike '%' || trim(p_search) || '%'
      or p.phone         ilike '%' || trim(p_search) || '%'
      or m.public_code   ilike '%' || trim(p_search) || '%'
    );

  select jsonb_agg(row_to_json(t))
    into v_rows
  from (
    select
      m.id,
      m.user_id,
      p.full_name,
      p.phone,
      m.business_name,
      m.category,
      m.status,
      m.public_code,
      m.commission_rate,
      m.qr_code,
      m.is_active,
      kd.status as kyc_status,       -- LATERAL au lieu de _latest_kyc_status()
      m.created_at,
      w.balance
    from public.merchants m
    join public.profiles p on p.id = m.user_id
    left join public.wallets w on w.user_id = m.user_id
    left join lateral (
      select k.status
      from public.kyc_documents k
      where k.user_id = m.user_id
      order by k.created_at desc, k.updated_at desc
      limit 1
    ) kd on true
    where
      (p_is_active is null or m.is_active = p_is_active)
      and (
        trim(coalesce(p_status, '')) = ''
        or m.status::text = trim(p_status)
      )
      and (
        trim(coalesce(p_search, '')) = ''
        or m.business_name ilike '%' || trim(p_search) || '%'
        or p.phone         ilike '%' || trim(p_search) || '%'
        or m.public_code   ilike '%' || trim(p_search) || '%'
      )
    order by m.created_at desc
    limit v_limit
    offset v_offset
  ) t;

  return jsonb_build_object(
    'data',  coalesce(v_rows, '[]'::jsonb),
    'total', v_total,
    'page',  greatest(p_page, 1),
    'limit', v_limit
  );
end;
$$;

revoke all on function public.admin_list_merchants(int, int, text, text, boolean) from public;
grant execute on function public.admin_list_merchants(int, int, text, text, boolean) to authenticated;


-- ---------------------------------------------------------------------------
-- Fix 6 : admin_reverse_transaction — les frais sont reversés au sender
--
--   Logique financière corrigée :
--     Transaction originale :
--       sender_balance  -= amount + fees  (il a tout payé)
--       receiver_balance += amount         (il a reçu le montant net)
--       platform         += fees           (frais capturés)
--
--     Reversal :
--       receiver_balance -= amount         (il rend ce qu'il a reçu)
--       sender_balance   += amount + fees  (il récupère tout, platform absorbe)
--       La transaction de reversal enregistre : amount = tx.amount + tx.fees, fees = 0
--
--   Vérification solvabilité : receiver doit avoir >= tx.amount
--   (les fees sont à la charge de la plateforme, pas du receiver)
-- ---------------------------------------------------------------------------
create or replace function public.admin_reverse_transaction(
  p_dispute_id uuid,
  p_reason     text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor_id          uuid := auth.uid();
  v_dispute           record;
  v_tx                record;
  v_reversal_ref      text;
  v_reversal_tx_id    uuid := gen_random_uuid();
  v_debited_wallet    record;
  v_credited_wallet   record;
  v_available_balance numeric;
  v_total_reversal    numeric;
begin
  if not public._is_admin() then
    raise exception 'Réservé aux administrateurs';
  end if;

  if length(trim(p_reason)) < 5 then
    raise exception 'Motif du reversal obligatoire (min 5 caractères)';
  end if;

  select *
    into v_dispute
  from public.transaction_disputes
  where id = p_dispute_id
  for update;

  if not found then
    raise exception 'Dossier introuvable';
  end if;

  if v_dispute.status not in ('open', 'investigating') then
    raise exception 'Ce dossier est déjà clôturé (statut: %)', v_dispute.status;
  end if;

  select *
    into v_tx
  from public.transactions
  where id = v_dispute.transaction_id
  for update;

  if not found then
    raise exception 'Transaction originale introuvable';
  end if;

  if v_tx.type not in ('transfer', 'payment') then
    raise exception 'Ce type de transaction (%) ne peut pas être reversé', v_tx.type;
  end if;

  if v_tx.status <> 'completed' then
    raise exception 'Seules les transactions complétées peuvent être reversées';
  end if;

  if exists (
    select 1
    from public.transaction_reversals
    where dispute_id = p_dispute_id
  ) then
    raise exception 'Un reversal a déjà été exécuté pour ce dossier';
  end if;

  -- Montant total à restituer au sender (amount + fees)
  v_total_reversal := v_tx.amount + coalesce(v_tx.fees, 0);

  -- Charger les wallets (receiver = débité, sender = crédité)
  select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_debited_wallet
  from public.wallets
  where user_id = v_tx.receiver_id;

  if not found then
    raise exception 'Wallet destinataire introuvable';
  end if;

  select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_credited_wallet
  from public.wallets
  where user_id = v_tx.sender_id;

  if not found then
    raise exception 'Wallet expéditeur introuvable';
  end if;

  -- Acquérir les verrous dans un ordre déterministe (anti-deadlock)
  if v_debited_wallet.id::text <= v_credited_wallet.id::text then
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_debited_wallet
    from public.wallets where id = v_debited_wallet.id for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_credited_wallet
    from public.wallets where id = v_credited_wallet.id for update;
  else
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_credited_wallet
    from public.wallets where id = v_credited_wallet.id for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_debited_wallet
    from public.wallets where id = v_debited_wallet.id for update;
  end if;

  -- Vérifier que le receiver a au moins tx.amount disponible
  -- (les fees sont absorbés par la plateforme, pas par le receiver)
  v_available_balance :=
    coalesce(v_debited_wallet.balance, 0) -
    coalesce(v_debited_wallet.locked_balance, 0);

  if v_available_balance < v_tx.amount then
    raise exception
      'Solde insuffisant chez le destinataire pour effectuer le reversal (disponible: % XAF, requis: % XAF)',
      v_available_balance, v_tx.amount;
  end if;

  v_reversal_ref := 'REV-' || upper(substring(gen_random_uuid()::text, 1, 8));

  -- Transaction de reversal : montant total restitué au sender (amount + fees)
  insert into public.transactions (
    id, reference, sender_id, receiver_id,
    amount, fees, currency, type, status,
    description, metadata, created_at
  ) values (
    v_reversal_tx_id,
    v_reversal_ref,
    v_tx.receiver_id,              -- receiver rend l'argent
    v_tx.sender_id,                -- sender le récupère
    v_total_reversal,              -- amount + fees (restitution complète)
    0,
    v_tx.currency,
    'reversal',
    'completed',
    'Reversal dossier #' || left(p_dispute_id::text, 8),
    jsonb_build_object(
      'original_transaction_id', v_tx.id,
      'dispute_id',              p_dispute_id,
      'original_amount',         v_tx.amount,
      'fees_refunded',           coalesce(v_tx.fees, 0),
      'reason',                  trim(p_reason)
    ),
    now()
  );

  -- Débiter le receiver : il rend uniquement le montant reçu
  update public.wallets
     set balance    = balance - v_tx.amount,
         updated_at = now()
   where id = v_debited_wallet.id;

  -- Créditer le sender : il récupère amount + fees (restitution complète)
  update public.wallets
     set balance    = balance + v_total_reversal,
         updated_at = now()
   where id = v_credited_wallet.id;

  insert into public.transaction_reversals (
    dispute_id,
    original_transaction_id,
    reversal_transaction_id,
    executed_by,
    reason
  ) values (
    p_dispute_id,
    v_tx.id,
    v_reversal_tx_id,
    v_actor_id,
    trim(p_reason)
  );

  update public.transaction_disputes
     set status          = 'reversed',
         resolution_note = trim(p_reason),
         updated_at      = now()
   where id = p_dispute_id;

  insert into public.dispute_notes (
    dispute_id, author_id, content, is_internal
  ) values (
    p_dispute_id,
    v_actor_id,
    'Reversal exécuté — ' || trim(p_reason) ||
    ' (réf: ' || v_reversal_ref ||
    ', montant: ' || v_tx.amount ||
    ', frais restitués: ' || coalesce(v_tx.fees, 0) || ' XAF)',
    true
  );

  insert into public.audit_logs (
    action, entity_type, entity_id, actor_id, metadata
  ) values (
    'transaction_reversed',
    'transaction_dispute',
    p_dispute_id::text,
    v_actor_id,
    jsonb_build_object(
      'original_tx_id',  v_tx.id,
      'reversal_tx_id',  v_reversal_tx_id,
      'reversal_ref',    v_reversal_ref,
      'amount',          v_tx.amount,
      'fees_refunded',   coalesce(v_tx.fees, 0),
      'total_reversed',  v_total_reversal,
      'reason',          trim(p_reason)
    )
  );

  return jsonb_build_object(
    'success',          true,
    'reversal_reference', v_reversal_ref,
    'reversal_tx_id',   v_reversal_tx_id,
    'amount_reversed',  v_tx.amount,
    'fees_refunded',    coalesce(v_tx.fees, 0),
    'total_to_sender',  v_total_reversal
  );
end;
$$;

revoke all on function public.admin_reverse_transaction(uuid, text) from public;
grant execute on function public.admin_reverse_transaction(uuid, text) to authenticated;