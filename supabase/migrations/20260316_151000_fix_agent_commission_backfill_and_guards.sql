-- =============================================================================
-- FIX AGENT COMMISSION + KYC/APPROVAL GUARDS
-- =============================================================================
-- Ce correctif fait 3 choses :
-- 1. Backfill les commissions manquées sur les anciens cashin/cashout
--    qui n'avaient pas encore de metadata.agent_commission
-- 2. Centralise le crédit de commission agent dans un helper privé
-- 3. Réécrit agent_cashin / agent_cashout / confirm_cashout_request
--    en gardant les garde-fous KYC + validation agent
-- =============================================================================

alter table public.agents
  add column if not exists commission_rate numeric(8,4) not null default 0.5000;


-- ---------------------------------------------------------------------------
-- Backfill historique idempotent
-- ---------------------------------------------------------------------------
with eligible as (
  select
    t.id as transaction_id,
    a.user_id as agent_user_id,
    round(t.amount * coalesce(a.commission_rate, 0.5) / 100, 2) as commission
  from public.transactions t
  join public.agents a
    on (
      (t.type::text = 'cashin' and t.sender_id = a.user_id)
      or
      (t.type::text = 'cashout' and t.receiver_id = a.user_id)
    )
  where t.status::text = 'completed'
    and t.type::text in ('cashin', 'cashout')
    and nullif(trim(coalesce(t.metadata ->> 'agent_commission', '')), '') is null
),
marked as (
  update public.transactions t
     set metadata = coalesce(t.metadata, '{}'::jsonb) || jsonb_build_object(
       'agent_commission', eligible.commission,
       'agent_commission_backfilled', true
     )
    from eligible
   where t.id = eligible.transaction_id
  returning eligible.agent_user_id, eligible.commission
)
update public.agents a
   set commission_balance = a.commission_balance + commissions.total_commission,
       updated_at = now()
  from (
    select
      agent_user_id,
      sum(commission) as total_commission
    from marked
    where commission > 0
    group by agent_user_id
  ) commissions
 where a.user_id = commissions.agent_user_id;


-- ---------------------------------------------------------------------------
-- Helper privé: crédite la commission d'un agent et retourne le montant crédité
-- ---------------------------------------------------------------------------
create or replace function public._credit_agent_commission(
  p_agent_user_id uuid,
  p_amount numeric
) returns numeric
language plpgsql
security definer
set search_path = public
as $$
declare
  v_commission_rate numeric := 0.5;
  v_commission numeric := 0;
begin
  if p_agent_user_id is null or p_amount is null or p_amount <= 0 then
    return 0;
  end if;

  select coalesce(a.commission_rate, 0.5)
    into v_commission_rate
  from public.agents a
  where a.user_id = p_agent_user_id
  limit 1;

  v_commission := round(p_amount * coalesce(v_commission_rate, 0.5) / 100, 2);

  if v_commission > 0 then
    update public.agents
       set commission_balance = commission_balance + v_commission,
           updated_at = now()
     where user_id = p_agent_user_id;
  end if;

  return coalesce(v_commission, 0);
end;
$$;

revoke all on function public._credit_agent_commission(uuid, numeric) from public;


-- ---------------------------------------------------------------------------
-- agent_cashin
-- ---------------------------------------------------------------------------
create or replace function public.agent_cashin(
  p_agent_id uuid,
  p_customer_phone text,
  p_amount numeric,
  p_pin_hash text,
  p_idempotency_key text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_agent record;
  v_customer record;
  v_customer_role text;
  v_agent_wallet record;
  v_customer_wallet record;
  v_reference text := public._tx_reference();
  v_transaction_id uuid := gen_random_uuid();
  v_cached_response jsonb;
  v_response jsonb;
  v_request_hash text;
  v_commission numeric := 0;
begin
  if auth.uid() is distinct from p_agent_id then
    raise exception 'Operation non autorisee';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Montant invalide';
  end if;

  select id, full_name, phone, role, kyc_tier, status, pin_hash
    into v_agent
  from public.profiles
  where id = p_agent_id;

  if not found then
    raise exception 'Agent introuvable';
  end if;

  if coalesce(v_agent.status::text, 'active') <> 'active' then
    raise exception 'Compte agent inactif';
  end if;

  if coalesce(v_agent.role::text, '') <> 'agent' then
    raise exception 'Ce compte n''est pas autorise a faire un depot';
  end if;

  if coalesce(v_agent.pin_hash, '') = '' or v_agent.pin_hash <> p_pin_hash then
    raise exception 'PIN incorrect';
  end if;

  perform public._assert_kyc_transaction_access(p_agent_id, v_agent.role::text);
  perform public._assert_agent_operational(p_agent_id);

  select id, full_name, phone, role, status
    into v_customer
  from public.profiles
  where phone = trim(p_customer_phone)
  limit 1;

  if not found then
    raise exception 'Client introuvable';
  end if;

  v_customer_role := coalesce(v_customer.role::text, '');

  if v_customer_role not in ('user', 'client') then
    raise exception 'Ce numero ne correspond pas a un compte client';
  end if;

  if coalesce(v_customer.status::text, 'active') <> 'active' then
    raise exception 'Compte client inactif';
  end if;

  if v_customer.id = p_agent_id then
    raise exception 'Depot vers le meme compte interdit';
  end if;

  perform public._enforce_limits(p_agent_id, v_agent.kyc_tier, p_amount);

  v_request_hash := encode(
    digest(
      concat_ws('|', p_agent_id::text, trim(p_customer_phone), p_amount::text),
      'sha256'
    ),
    'hex'
  );

  v_cached_response := public._use_or_reserve_idempotency(
    p_agent_id,
    'cashin',
    p_idempotency_key,
    v_request_hash
  );

  if v_cached_response is not null then
    return v_cached_response;
  end if;

  select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_agent_wallet
  from public.wallets
  where user_id = p_agent_id;

  if not found then
    raise exception 'Wallet agent introuvable';
  end if;

  select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_customer_wallet
  from public.wallets
  where user_id = v_customer.id;

  if not found then
    raise exception 'Wallet client introuvable';
  end if;

  if v_agent_wallet.id::text <= v_customer_wallet.id::text then
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_agent_wallet
    from public.wallets
    where id = v_agent_wallet.id
    for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets
    where id = v_customer_wallet.id
    for update;
  else
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets
    where id = v_customer_wallet.id
    for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_agent_wallet
    from public.wallets
    where id = v_agent_wallet.id
    for update;
  end if;

  if (coalesce(v_agent_wallet.balance, 0) - coalesce(v_agent_wallet.locked_balance, 0)) < p_amount then
    raise exception 'Solde agent insuffisant';
  end if;

  update public.wallets
     set balance = balance - p_amount,
         updated_at = now()
   where id = v_agent_wallet.id;

  update public.wallets
     set balance = balance + p_amount,
         updated_at = now()
   where id = v_customer_wallet.id;

  v_commission := public._credit_agent_commission(p_agent_id, p_amount);

  insert into public.transactions (
    id,
    reference,
    sender_id,
    receiver_id,
    amount,
    fees,
    currency,
    type,
    status,
    description,
    metadata,
    idempotency_key,
    created_at
  ) values (
    v_transaction_id,
    v_reference,
    p_agent_id,
    v_customer.id,
    p_amount,
    0,
    'XAF',
    'cashin',
    'completed',
    'Depot especes',
    jsonb_build_object(
      'agent_name', coalesce(v_agent.full_name, 'Agent'),
      'customer_name', coalesce(v_customer.full_name, 'Client'),
      'agent_commission', v_commission
    ),
    p_idempotency_key,
    now()
  );

  v_response := jsonb_build_object(
    'success', true,
    'transaction_id', v_transaction_id,
    'reference', v_reference,
    'commission', v_commission
  );

  return public._store_idempotent_response(
    p_agent_id,
    'cashin',
    p_idempotency_key,
    v_response
  );
end;
$$;

revoke all on function public.agent_cashin(uuid, text, numeric, text, text) from public;
grant execute on function public.agent_cashin(uuid, text, numeric, text, text) to authenticated;


-- ---------------------------------------------------------------------------
-- agent_cashout
-- ---------------------------------------------------------------------------
create or replace function public.agent_cashout(
  p_customer_id uuid,
  p_agent_phone text,
  p_amount numeric,
  p_pin_hash text,
  p_idempotency_key text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_customer record;
  v_agent record;
  v_customer_wallet record;
  v_agent_wallet record;
  v_fee numeric := public._fee_for_transaction('cashout', p_amount);
  v_total_debit numeric := p_amount + v_fee;
  v_reference text := public._tx_reference();
  v_transaction_id uuid := gen_random_uuid();
  v_cached_response jsonb;
  v_response jsonb;
  v_request_hash text;
  v_commission numeric := 0;
begin
  if auth.uid() is distinct from p_customer_id then
    raise exception 'Opération non autorisée';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Montant invalide';
  end if;

  select id, full_name, phone, role, kyc_tier, status, pin_hash
    into v_customer
  from public.profiles
  where id = p_customer_id;

  if not found then
    raise exception 'Client introuvable';
  end if;

  if coalesce(v_customer.status::text, 'active') <> 'active' then
    raise exception 'Compte client inactif';
  end if;

  if coalesce(v_customer.pin_hash, '') = '' or v_customer.pin_hash <> p_pin_hash then
    raise exception 'PIN incorrect';
  end if;

  perform public._assert_kyc_transaction_access(p_customer_id, v_customer.role::text);

  select id, full_name, phone, role, status
    into v_agent
  from public.profiles
  where phone = trim(p_agent_phone)
    and role = 'agent'
  limit 1;

  if not found then
    raise exception 'Agent introuvable';
  end if;

  if coalesce(v_agent.status::text, 'active') <> 'active' then
    raise exception 'Compte agent inactif';
  end if;

  perform public._assert_kyc_transaction_access(v_agent.id, v_agent.role::text);
  perform public._assert_agent_operational(v_agent.id);

  if v_agent.id = p_customer_id then
    raise exception 'Retrait sur le meme compte interdit';
  end if;

  perform public._enforce_limits(p_customer_id, v_customer.kyc_tier, v_total_debit);

  v_request_hash := encode(
    digest(
      concat_ws('|', p_customer_id::text, trim(p_agent_phone), p_amount::text),
      'sha256'
    ),
    'hex'
  );

  v_cached_response := public._use_or_reserve_idempotency(
    p_customer_id,
    'cashout',
    p_idempotency_key,
    v_request_hash
  );

  if v_cached_response is not null then
    return v_cached_response;
  end if;

  select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_customer_wallet
  from public.wallets
  where user_id = p_customer_id;

  if not found then
    raise exception 'Wallet client introuvable';
  end if;

  select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_agent_wallet
  from public.wallets
  where user_id = v_agent.id;

  if not found then
    raise exception 'Wallet agent introuvable';
  end if;

  if v_customer_wallet.id::text <= v_agent_wallet.id::text then
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets
    where id = v_customer_wallet.id
    for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_agent_wallet
    from public.wallets
    where id = v_agent_wallet.id
    for update;
  else
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_agent_wallet
    from public.wallets
    where id = v_agent_wallet.id
    for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets
    where id = v_customer_wallet.id
    for update;
  end if;

  if (coalesce(v_customer_wallet.balance, 0) - coalesce(v_customer_wallet.locked_balance, 0)) < v_total_debit then
    raise exception 'Solde insuffisant';
  end if;

  update public.wallets
     set balance = balance - v_total_debit,
         updated_at = now()
   where id = v_customer_wallet.id;

  update public.wallets
     set balance = balance + p_amount,
         updated_at = now()
   where id = v_agent_wallet.id;

  v_commission := public._credit_agent_commission(v_agent.id, p_amount);

  insert into public.transactions (
    id,
    reference,
    sender_id,
    receiver_id,
    amount,
    fees,
    currency,
    type,
    status,
    description,
    metadata,
    idempotency_key,
    created_at
  ) values (
    v_transaction_id,
    v_reference,
    p_customer_id,
    v_agent.id,
    p_amount,
    v_fee,
    'XAF',
    'cashout',
    'completed',
    'Retrait espèces',
    jsonb_build_object(
      'agent_name', coalesce(v_agent.full_name, 'Agent'),
      'agent_commission', v_commission
    ),
    p_idempotency_key,
    now()
  );

  v_response := jsonb_build_object(
    'success', true,
    'transaction_id', v_transaction_id,
    'reference', v_reference,
    'commission', v_commission
  );

  return public._store_idempotent_response(
    p_customer_id,
    'cashout',
    p_idempotency_key,
    v_response
  );
end;
$$;

revoke all on function public.agent_cashout(uuid, text, numeric, text, text) from public;
grant execute on function public.agent_cashout(uuid, text, numeric, text, text) to authenticated;


-- ---------------------------------------------------------------------------
-- confirm_cashout_request
-- ---------------------------------------------------------------------------
create or replace function public.confirm_cashout_request(
  p_customer_id uuid,
  p_request_id text,
  p_pin_hash text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_request record;
  v_customer record;
  v_agent record;
  v_customer_wallet record;
  v_agent_wallet record;
  v_transaction_id uuid;
  v_reference text;
  v_commission numeric := 0;
begin
  if auth.uid() is distinct from p_customer_id then
    raise exception 'Operation non autorisee';
  end if;

  if coalesce(trim(p_request_id), '') = '' then
    raise exception 'Identifiant de demande manquant';
  end if;

  select *
    into v_request
  from public.cashout_requests
  where request_id = trim(p_request_id)
    and customer_id = p_customer_id
  for update;

  if not found then
    raise exception 'Demande de retrait introuvable';
  end if;

  if v_request.status = 'completed' then
    return jsonb_build_object(
      'success', true,
      'request_id', v_request.request_id,
      'status', v_request.status,
      'transaction_id', v_request.transaction_id,
      'reference', v_request.transaction_reference,
      'amount', v_request.amount,
      'fee', v_request.fee,
      'total_debit', v_request.total_debit,
      'agent_name', v_request.agent_name,
      'agent_phone', v_request.agent_phone,
      'completed_at', v_request.used_at
    );
  end if;

  perform public._expire_cashout_requests(trim(p_request_id));

  select *
    into v_request
  from public.cashout_requests
  where request_id = trim(p_request_id)
    and customer_id = p_customer_id
  for update;

  if v_request.status <> 'awaiting_customer_confirmation' then
    raise exception 'Cette demande n''attend pas de confirmation client';
  end if;

  if v_request.expires_at <= now() then
    update public.cashout_requests
       set status = 'expired',
           updated_at = now()
     where id = v_request.id;
    raise exception 'Cette demande de retrait a expire';
  end if;

  select id, full_name, phone, role, status, pin_hash, kyc_tier
    into v_customer
  from public.profiles
  where id = p_customer_id;

  if not found then
    raise exception 'Client introuvable';
  end if;

  if coalesce(v_customer.status::text, 'active') <> 'active' then
    raise exception 'Compte client inactif';
  end if;

  if coalesce(v_customer.pin_hash, '') = '' or v_customer.pin_hash <> p_pin_hash then
    raise exception 'PIN incorrect';
  end if;

  perform public._assert_kyc_transaction_access(p_customer_id, v_customer.role::text);

  select id, full_name, phone, role, status
    into v_agent
  from public.profiles
  where id = v_request.agent_id;

  if not found then
    raise exception 'Agent introuvable';
  end if;

  if coalesce(v_agent.role::text, '') <> 'agent' then
    raise exception 'Le compte agent n''est plus autorise';
  end if;

  if coalesce(v_agent.status::text, 'active') <> 'active' then
    raise exception 'Compte agent inactif';
  end if;

  perform public._assert_kyc_transaction_access(v_agent.id, v_agent.role::text);
  perform public._assert_agent_operational(v_agent.id);

  if coalesce(v_request.amount, 0) <= 0 or coalesce(v_request.total_debit, 0) <= 0 then
    raise exception 'Demande de retrait incomplete';
  end if;

  perform public._enforce_limits(
    p_customer_id,
    v_customer.kyc_tier::text,
    v_request.total_debit
  );

  select id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_customer_wallet
  from public.wallets
  where user_id = p_customer_id;

  if not found then
    raise exception 'Wallet client introuvable';
  end if;

  select id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_agent_wallet
  from public.wallets
  where user_id = v_request.agent_id;

  if not found then
    raise exception 'Wallet agent introuvable';
  end if;

  if v_customer_wallet.id::text <= v_agent_wallet.id::text then
    select id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets
    where id = v_customer_wallet.id
    for update;

    select id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_agent_wallet
    from public.wallets
    where id = v_agent_wallet.id
    for update;
  else
    select id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_agent_wallet
    from public.wallets
    where id = v_agent_wallet.id
    for update;

    select id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets
    where id = v_customer_wallet.id
    for update;
  end if;

  if (coalesce(v_customer_wallet.balance, 0) - coalesce(v_customer_wallet.locked_balance, 0)) < v_request.total_debit then
    raise exception 'Solde insuffisant';
  end if;

  update public.wallets
     set balance = balance - v_request.total_debit,
         updated_at = now()
   where id = v_customer_wallet.id;

  update public.wallets
     set balance = balance + v_request.amount,
         updated_at = now()
   where id = v_agent_wallet.id;

  v_commission := public._credit_agent_commission(v_request.agent_id, v_request.amount);

  v_transaction_id := gen_random_uuid();
  v_reference := public._tx_reference();

  insert into public.transactions (
    id,
    reference,
    sender_id,
    receiver_id,
    amount,
    fees,
    currency,
    type,
    status,
    description,
    metadata,
    idempotency_key,
    created_at
  ) values (
    v_transaction_id,
    v_reference,
    p_customer_id,
    v_request.agent_id,
    v_request.amount,
    coalesce(v_request.fee, 0),
    'XAF',
    'cashout',
    'completed',
    'Retrait QR',
    jsonb_build_object(
      'agent_name', coalesce(v_request.agent_name, 'Agent'),
      'cashout_request_id', v_request.id::text,
      'method', 'qr',
      'agent_commission', v_commission
    ),
    v_request.request_id,
    now()
  );

  update public.cashout_requests
     set status = 'completed',
         used_at = now(),
         transaction_id = v_transaction_id,
         transaction_reference = v_reference,
         updated_at = now()
   where id = v_request.id;

  return jsonb_build_object(
    'success', true,
    'request_id', v_request.request_id,
    'status', 'completed',
    'transaction_id', v_transaction_id,
    'reference', v_reference,
    'amount', v_request.amount,
    'fee', v_request.fee,
    'total_debit', v_request.total_debit,
    'agent_name', v_request.agent_name,
    'agent_phone', v_request.agent_phone,
    'completed_at', now(),
    'commission', v_commission
  );
end;
$$;

revoke all on function public.confirm_cashout_request(uuid, text, text) from public;
grant execute on function public.confirm_cashout_request(uuid, text, text) to authenticated;
