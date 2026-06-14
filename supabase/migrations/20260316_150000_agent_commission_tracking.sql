-- =============================================================================
-- AGENT COMMISSION TRACKING
-- =============================================================================
-- 1. Ajoute commission_rate sur la table agents (0.5% par défaut)
-- 2. Réécrit agent_cashin  → crédite commission_balance à chaque cash-in
-- 3. Réécrit agent_cashout → crédite commission_balance à chaque cash-out
-- 4. Met à jour confirm_cashout_request → crédite commission_balance (flux QR)
-- =============================================================================

-- ---------------------------------------------------------------------------
-- 1. Colonne commission_rate sur agents
-- ---------------------------------------------------------------------------
alter table public.agents
  add column if not exists commission_rate numeric(8,4) not null default 0.5000;

comment on column public.agents.commission_rate
  is 'Taux de commission en % (ex: 0.5 = 0.5%). Ajusté par le backoffice.';


-- ---------------------------------------------------------------------------
-- 2. agent_cashin — avec commission
-- ---------------------------------------------------------------------------
create or replace function public.agent_cashin(
  p_agent_id        uuid,
  p_customer_phone  text,
  p_amount          numeric,
  p_pin_hash        text,
  p_idempotency_key text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_agent           record;
  v_agent_record    record;   -- row in agents table
  v_customer        record;
  v_agent_wallet    record;
  v_customer_wallet record;
  v_reference       text    := public._tx_reference();
  v_transaction_id  uuid    := gen_random_uuid();
  v_cached_response jsonb;
  v_response        jsonb;
  v_request_hash    text;
  v_commission_rate numeric;
  v_commission      numeric;
begin
  if auth.uid() is distinct from p_agent_id then
    raise exception 'Opération non autorisée';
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

  if coalesce(v_agent.status, 'active') <> 'active' then
    raise exception 'Compte agent inactif';
  end if;

  if coalesce(v_agent.role::text, '') <> 'agent' then
    raise exception 'Ce compte n''est pas autorisé à faire un dépôt';
  end if;

  if coalesce(v_agent.pin_hash, '') = '' or v_agent.pin_hash <> p_pin_hash then
    raise exception 'PIN incorrect';
  end if;

  select id, full_name, phone, role, status
    into v_customer
  from public.profiles
  where phone = trim(p_customer_phone)
  limit 1;

  if not found then
    raise exception 'Client introuvable';
  end if;

  if coalesce(v_customer.status, 'active') <> 'active' then
    raise exception 'Compte client inactif';
  end if;

  if v_customer.id = p_agent_id then
    raise exception 'Dépôt vers le même compte interdit';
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
    from public.wallets where id = v_agent_wallet.id for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets where id = v_customer_wallet.id for update;
  else
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets where id = v_customer_wallet.id for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_agent_wallet
    from public.wallets where id = v_agent_wallet.id for update;
  end if;

  if (coalesce(v_agent_wallet.balance, 0) - coalesce(v_agent_wallet.locked_balance, 0)) < p_amount then
    raise exception 'Solde agent insuffisant';
  end if;

  -- Débit agent / crédit client
  update public.wallets
     set balance = balance - p_amount, updated_at = now()
   where id = v_agent_wallet.id;

  update public.wallets
     set balance = balance + p_amount, updated_at = now()
   where id = v_customer_wallet.id;

  -- Commission agent
  select coalesce(a.commission_rate, 0.5)
    into v_commission_rate
  from public.agents a
  where a.user_id = p_agent_id;

  v_commission := round(p_amount * v_commission_rate / 100, 2);

  if v_commission > 0 then
    update public.agents
       set commission_balance = commission_balance + v_commission,
           updated_at         = now()
     where user_id = p_agent_id;
  end if;

  insert into public.transactions (
    id, reference, sender_id, receiver_id,
    amount, fees, currency, type, status,
    description, metadata, idempotency_key, created_at
  ) values (
    v_transaction_id, v_reference,
    p_agent_id, v_customer.id,
    p_amount, 0, 'XAF', 'cashin', 'completed',
    'Dépôt espèces',
    jsonb_build_object(
      'customer_name',  coalesce(v_customer.full_name, 'Client'),
      'agent_commission', v_commission
    ),
    p_idempotency_key, now()
  );

  v_response := jsonb_build_object(
    'success',        true,
    'transaction_id', v_transaction_id,
    'reference',      v_reference,
    'commission',     v_commission
  );

  return public._store_idempotent_response(
    p_agent_id, 'cashin', p_idempotency_key, v_response
  );
end;
$$;

revoke all on function public.agent_cashin(uuid, text, numeric, text, text) from public;
grant execute on function public.agent_cashin(uuid, text, numeric, text, text) to authenticated;


-- ---------------------------------------------------------------------------
-- 3. agent_cashout — avec commission
-- ---------------------------------------------------------------------------
create or replace function public.agent_cashout(
  p_customer_id     uuid,
  p_agent_phone     text,
  p_amount          numeric,
  p_pin_hash        text,
  p_idempotency_key text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_customer        record;
  v_agent           record;
  v_customer_wallet record;
  v_agent_wallet    record;
  v_fee             numeric := public._fee_for_transaction('cashout', p_amount);
  v_total_debit     numeric := p_amount + v_fee;
  v_reference       text    := public._tx_reference();
  v_transaction_id  uuid    := gen_random_uuid();
  v_cached_response jsonb;
  v_response        jsonb;
  v_request_hash    text;
  v_commission_rate numeric;
  v_commission      numeric;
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

  if coalesce(v_customer.status, 'active') <> 'active' then
    raise exception 'Compte client inactif';
  end if;

  if coalesce(v_customer.pin_hash, '') = '' or v_customer.pin_hash <> p_pin_hash then
    raise exception 'PIN incorrect';
  end if;

  select id, full_name, phone, role, status
    into v_agent
  from public.profiles
  where phone = trim(p_agent_phone)
    and role = 'agent'
  limit 1;

  if not found then
    raise exception 'Agent introuvable';
  end if;

  if coalesce(v_agent.status, 'active') <> 'active' then
    raise exception 'Compte agent inactif';
  end if;

  if v_agent.id = p_customer_id then
    raise exception 'Retrait sur le même compte interdit';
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
    p_customer_id, 'cashout', p_idempotency_key, v_request_hash
  );

  if v_cached_response is not null then
    return v_cached_response;
  end if;

  select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_customer_wallet
  from public.wallets where user_id = p_customer_id;

  if not found then
    raise exception 'Wallet client introuvable';
  end if;

  select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_agent_wallet
  from public.wallets where user_id = v_agent.id;

  if not found then
    raise exception 'Wallet agent introuvable';
  end if;

  if v_customer_wallet.id::text <= v_agent_wallet.id::text then
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets where id = v_customer_wallet.id for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_agent_wallet
    from public.wallets where id = v_agent_wallet.id for update;
  else
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_agent_wallet
    from public.wallets where id = v_agent_wallet.id for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets where id = v_customer_wallet.id for update;
  end if;

  if (coalesce(v_customer_wallet.balance, 0) - coalesce(v_customer_wallet.locked_balance, 0)) < v_total_debit then
    raise exception 'Solde insuffisant';
  end if;

  update public.wallets
     set balance = balance - v_total_debit, updated_at = now()
   where id = v_customer_wallet.id;

  update public.wallets
     set balance = balance + p_amount, updated_at = now()
   where id = v_agent_wallet.id;

  -- Commission agent
  select coalesce(a.commission_rate, 0.5)
    into v_commission_rate
  from public.agents a
  where a.user_id = v_agent.id;

  v_commission := round(p_amount * v_commission_rate / 100, 2);

  if v_commission > 0 then
    update public.agents
       set commission_balance = commission_balance + v_commission,
           updated_at         = now()
     where user_id = v_agent.id;
  end if;

  insert into public.transactions (
    id, reference, sender_id, receiver_id,
    amount, fees, currency, type, status,
    description, metadata, idempotency_key, created_at
  ) values (
    v_transaction_id, v_reference,
    p_customer_id, v_agent.id,
    p_amount, v_fee, 'XAF', 'cashout', 'completed',
    'Retrait espèces',
    jsonb_build_object(
      'agent_name',       coalesce(v_agent.full_name, 'Agent'),
      'agent_commission', v_commission
    ),
    p_idempotency_key, now()
  );

  v_response := jsonb_build_object(
    'success',        true,
    'transaction_id', v_transaction_id,
    'reference',      v_reference
  );

  return public._store_idempotent_response(
    p_customer_id, 'cashout', p_idempotency_key, v_response
  );
end;
$$;

revoke all on function public.agent_cashout(uuid, text, numeric, text, text) from public;
grant execute on function public.agent_cashout(uuid, text, numeric, text, text) to authenticated;


-- ---------------------------------------------------------------------------
-- 4. confirm_cashout_request — avec commission (flux QR)
-- ---------------------------------------------------------------------------
create or replace function public.confirm_cashout_request(
  p_customer_id uuid,
  p_request_id  text,
  p_pin_hash    text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_request         record;
  v_customer        record;
  v_agent           record;
  v_customer_wallet record;
  v_agent_wallet    record;
  v_transaction_id  uuid;
  v_reference       text;
  v_commission_rate numeric;
  v_commission      numeric;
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

  -- Idempotency: déjà complété
  if v_request.status = 'completed' then
    return jsonb_build_object(
      'success',        true,
      'request_id',     v_request.request_id,
      'status',         v_request.status,
      'transaction_id', v_request.transaction_id,
      'reference',      v_request.transaction_reference,
      'amount',         v_request.amount,
      'fee',            v_request.fee,
      'total_debit',    v_request.total_debit,
      'agent_name',     v_request.agent_name,
      'agent_phone',    v_request.agent_phone,
      'completed_at',   v_request.used_at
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
       set status = 'expired', updated_at = now()
     where id = v_request.id;
    raise exception 'Cette demande de retrait a expiré';
  end if;

  select id, full_name, phone, status, pin_hash, kyc_tier
    into v_customer
  from public.profiles where id = p_customer_id;

  if not found then
    raise exception 'Client introuvable';
  end if;

  if coalesce(v_customer.status::text, 'active') <> 'active' then
    raise exception 'Compte client inactif';
  end if;

  if coalesce(v_customer.pin_hash, '') = '' or v_customer.pin_hash <> p_pin_hash then
    raise exception 'PIN incorrect';
  end if;

  select id, full_name, phone, role, status
    into v_agent
  from public.profiles where id = v_request.agent_id;

  if not found then
    raise exception 'Agent introuvable';
  end if;

  if coalesce(v_agent.role::text, '') <> 'agent' then
    raise exception 'Le compte agent n''est plus autorisé';
  end if;

  if coalesce(v_agent.status::text, 'active') <> 'active' then
    raise exception 'Compte agent inactif';
  end if;

  if coalesce(v_request.amount, 0) <= 0 or coalesce(v_request.total_debit, 0) <= 0 then
    raise exception 'Demande de retrait incomplète';
  end if;

  perform public._enforce_limits(
    p_customer_id, v_customer.kyc_tier::text, v_request.total_debit
  );

  select id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_customer_wallet
  from public.wallets where user_id = p_customer_id;

  if not found then
    raise exception 'Wallet client introuvable';
  end if;

  select id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_agent_wallet
  from public.wallets where user_id = v_request.agent_id;

  if not found then
    raise exception 'Wallet agent introuvable';
  end if;

  if v_customer_wallet.id::text <= v_agent_wallet.id::text then
    select id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets where id = v_customer_wallet.id for update;

    select id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_agent_wallet
    from public.wallets where id = v_agent_wallet.id for update;
  else
    select id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_agent_wallet
    from public.wallets where id = v_agent_wallet.id for update;

    select id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets where id = v_customer_wallet.id for update;
  end if;

  if (coalesce(v_customer_wallet.balance, 0) - coalesce(v_customer_wallet.locked_balance, 0)) < v_request.total_debit then
    raise exception 'Solde insuffisant';
  end if;

  update public.wallets
     set balance = balance - v_request.total_debit, updated_at = now()
   where id = v_customer_wallet.id;

  update public.wallets
     set balance = balance + v_request.amount, updated_at = now()
   where id = v_agent_wallet.id;

  -- Commission agent
  select coalesce(a.commission_rate, 0.5)
    into v_commission_rate
  from public.agents a
  where a.user_id = v_request.agent_id;

  v_commission := round(v_request.amount * v_commission_rate / 100, 2);

  if v_commission > 0 then
    update public.agents
       set commission_balance = commission_balance + v_commission,
           updated_at         = now()
     where user_id = v_request.agent_id;
  end if;

  v_transaction_id := gen_random_uuid();
  v_reference      := public._tx_reference();

  insert into public.transactions (
    id, reference, sender_id, receiver_id,
    amount, fees, currency, type, status,
    description, metadata, idempotency_key, created_at
  ) values (
    v_transaction_id, v_reference,
    p_customer_id, v_request.agent_id,
    v_request.amount, v_request.fee, 'XAF', 'cashout', 'completed',
    'Retrait QR',
    jsonb_build_object(
      'agent_name',           coalesce(v_agent.full_name, 'Agent'),
      'cashout_request_id',   v_request.id::text,
      'method',               'qr',
      'agent_commission',     v_commission
    ),
    v_request.request_id, now()
  );

  update public.cashout_requests
     set status                = 'completed',
         transaction_id        = v_transaction_id,
         transaction_reference = v_reference,
         used_at               = now(),
         updated_at            = now()
   where id = v_request.id;

  return jsonb_build_object(
    'success',        true,
    'request_id',     v_request.request_id,
    'status',         'completed',
    'transaction_id', v_transaction_id,
    'reference',      v_reference,
    'amount',         v_request.amount,
    'fee',            v_request.fee,
    'total_debit',    v_request.total_debit,
    'agent_name',     coalesce(v_agent.full_name, 'Agent'),
    'agent_phone',    v_agent.phone,
    'completed_at',   now()
  );
end;
$$;

revoke all on function public.confirm_cashout_request(uuid, text, text) from public;
grant execute on function public.confirm_cashout_request(uuid, text, text) to authenticated;
