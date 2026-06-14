create extension if not exists pgcrypto;

create table if not exists public.transaction_idempotency (
  id bigserial primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  operation text not null,
  idempotency_key text not null,
  request_hash text not null,
  response jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, operation, idempotency_key)
);

alter table public.transaction_idempotency enable row level security;

alter table if exists public.profiles
  add column if not exists pin_hash text,
  add column if not exists role text default 'user',
  add column if not exists kyc_tier text default 'tier1',
  add column if not exists status text default 'active',
  add column if not exists full_name text,
  add column if not exists phone text;

alter table if exists public.wallets
  add column if not exists locked_balance numeric(18, 2) not null default 0,
  add column if not exists currency text not null default 'XAF',
  add column if not exists updated_at timestamptz not null default now();

alter table if exists public.transactions
  add column if not exists reference text,
  add column if not exists sender_id uuid,
  add column if not exists receiver_id uuid,
  add column if not exists amount numeric(18, 2),
  add column if not exists fees numeric(18, 2) not null default 0,
  add column if not exists currency text not null default 'XAF',
  add column if not exists type text,
  add column if not exists status text,
  add column if not exists description text,
  add column if not exists metadata jsonb not null default '{}'::jsonb,
  add column if not exists idempotency_key text,
  add column if not exists created_at timestamptz not null default now();

create index if not exists idx_profiles_phone on public.profiles (phone);
create index if not exists idx_wallets_user_id on public.wallets (user_id);
create index if not exists idx_transactions_sender_created_at on public.transactions (sender_id, created_at desc);
create index if not exists idx_transactions_receiver_created_at on public.transactions (receiver_id, created_at desc);
create index if not exists idx_transactions_reference on public.transactions (reference);

create or replace function public._fee_for_transaction(
  p_type text,
  p_amount numeric
) returns numeric
language plpgsql
immutable
as $$
begin
  if p_amount is null or p_amount <= 0 then
    return 0;
  end if;

  case p_type
    when 'transfer' then
      return greatest(ceil(p_amount * 0.01), 50);
    when 'cashout' then
      return greatest(ceil(p_amount * 0.015), 50);
    when 'payment' then
      return greatest(ceil(p_amount * 0.005), 50);
    else
      return 0;
  end case;
end;
$$;

create or replace function public._tx_reference()
returns text
language sql
volatile
as $$
  select
    'TXN-' ||
    to_char(now(), 'YYYYMMDDHH24MISS') ||
    '-' ||
    upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
$$;

create or replace function public._enforce_limits(
  p_actor_id uuid,
  p_kyc_tier text,
  p_total_amount numeric
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_max_tx numeric;
  v_max_daily numeric;
  v_today_total numeric;
begin
  case coalesce(p_kyc_tier, 'tier1')
    when 'tier2' then
      v_max_tx := 1000000;
      v_max_daily := 3000000;
    when 'tier3' then
      v_max_tx := 1000000;
      v_max_daily := 3000000;
    else
      v_max_tx := 50000;
      v_max_daily := 100000;
  end case;

  if p_total_amount > v_max_tx then
    raise exception 'Montant au-dessus de la limite autorisée';
  end if;

  select coalesce(sum(amount + coalesce(fees, 0)), 0)
    into v_today_total
  from public.transactions
  where sender_id = p_actor_id
    and status = 'completed'
    and created_at >= date_trunc('day', now());

  if v_today_total + p_total_amount > v_max_daily then
    raise exception 'Limite journalière dépassée';
  end if;
end;
$$;

create or replace function public._use_or_reserve_idempotency(
  p_user_id uuid,
  p_operation text,
  p_idempotency_key text,
  p_request_hash text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_existing_response jsonb;
  v_existing_hash text;
begin
  if coalesce(trim(p_idempotency_key), '') = '' then
    raise exception 'Clé d''idempotence manquante';
  end if;

  insert into public.transaction_idempotency (
    user_id,
    operation,
    idempotency_key,
    request_hash
  )
  values (
    p_user_id,
    p_operation,
    p_idempotency_key,
    p_request_hash
  )
  on conflict (user_id, operation, idempotency_key) do nothing;

  select response, request_hash
    into v_existing_response, v_existing_hash
  from public.transaction_idempotency
  where user_id = p_user_id
    and operation = p_operation
    and idempotency_key = p_idempotency_key
  for update;

  if v_existing_hash is distinct from p_request_hash then
    raise exception 'Clé d''idempotence déjà utilisée pour une autre requête';
  end if;

  return v_existing_response;
end;
$$;

create or replace function public._store_idempotent_response(
  p_user_id uuid,
  p_operation text,
  p_idempotency_key text,
  p_response jsonb
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.transaction_idempotency
     set response = p_response,
         updated_at = now()
   where user_id = p_user_id
     and operation = p_operation
     and idempotency_key = p_idempotency_key;

  return p_response;
end;
$$;

create or replace function public.transfer_funds(
  p_sender_id uuid,
  p_receiver_phone text,
  p_amount numeric,
  p_pin_hash text,
  p_idempotency_key text,
  p_description text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sender record;
  v_receiver record;
  v_sender_wallet record;
  v_receiver_wallet record;
  v_fee numeric := public._fee_for_transaction('transfer', p_amount);
  v_total_debit numeric := p_amount + v_fee;
  v_reference text := public._tx_reference();
  v_transaction_id uuid := gen_random_uuid();
  v_cached_response jsonb;
  v_response jsonb;
  v_request_hash text;
begin
  if auth.uid() is distinct from p_sender_id then
    raise exception 'Opération non autorisée';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Montant invalide';
  end if;

  select id, full_name, phone, role, kyc_tier, status, pin_hash
    into v_sender
  from public.profiles
  where id = p_sender_id;

  if not found then
    raise exception 'Expéditeur introuvable';
  end if;

  if coalesce(v_sender.status, 'active') <> 'active' then
    raise exception 'Compte expéditeur inactif';
  end if;

  if coalesce(v_sender.pin_hash, '') = '' or v_sender.pin_hash <> p_pin_hash then
    raise exception 'PIN incorrect';
  end if;

  select id, full_name, phone, role, status
    into v_receiver
  from public.profiles
  where phone = trim(p_receiver_phone)
  limit 1;

  if not found then
    raise exception 'Destinataire introuvable';
  end if;

  if coalesce(v_receiver.status, 'active') <> 'active' then
    raise exception 'Destinataire inactif';
  end if;

  if v_receiver.id = p_sender_id then
    raise exception 'Transfert vers le même compte interdit';
  end if;

  perform public._enforce_limits(p_sender_id, v_sender.kyc_tier, v_total_debit);

  v_request_hash := encode(
    digest(
      concat_ws(
        '|',
        p_sender_id::text,
        trim(p_receiver_phone),
        p_amount::text,
        coalesce(trim(p_description), '')
      ),
      'sha256'
    ),
    'hex'
  );

  v_cached_response := public._use_or_reserve_idempotency(
    p_sender_id,
    'transfer',
    p_idempotency_key,
    v_request_hash
  );

  if v_cached_response is not null then
    return v_cached_response;
  end if;

  select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_sender_wallet
  from public.wallets
  where user_id = p_sender_id;

  if not found then
    raise exception 'Wallet expéditeur introuvable';
  end if;

  select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_receiver_wallet
  from public.wallets
  where user_id = v_receiver.id;

  if not found then
    raise exception 'Wallet destinataire introuvable';
  end if;

  if v_sender_wallet.id::text <= v_receiver_wallet.id::text then
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_sender_wallet
    from public.wallets
    where id = v_sender_wallet.id
    for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_receiver_wallet
    from public.wallets
    where id = v_receiver_wallet.id
    for update;
  else
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_receiver_wallet
    from public.wallets
    where id = v_receiver_wallet.id
    for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_sender_wallet
    from public.wallets
    where id = v_sender_wallet.id
    for update;
  end if;

  if (coalesce(v_sender_wallet.balance, 0) - coalesce(v_sender_wallet.locked_balance, 0)) < v_total_debit then
    raise exception 'Solde insuffisant';
  end if;

  update public.wallets
     set balance = balance - v_total_debit,
         updated_at = now()
   where id = v_sender_wallet.id;

  update public.wallets
     set balance = balance + p_amount,
         updated_at = now()
   where id = v_receiver_wallet.id;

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
    p_sender_id,
    v_receiver.id,
    p_amount,
    v_fee,
    'XAF',
    'transfer',
    'completed',
    nullif(trim(coalesce(p_description, '')), ''),
    '{}'::jsonb,
    p_idempotency_key,
    now()
  );

  v_response := jsonb_build_object(
    'success', true,
    'transaction_id', v_transaction_id,
    'reference', v_reference
  );

  return public._store_idempotent_response(
    p_sender_id,
    'transfer',
    p_idempotency_key,
    v_response
  );
end;
$$;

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
  v_agent_wallet record;
  v_customer_wallet record;
  v_reference text := public._tx_reference();
  v_transaction_id uuid := gen_random_uuid();
  v_cached_response jsonb;
  v_response jsonb;
  v_request_hash text;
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
    'Dépôt espèces',
    jsonb_build_object('agent_name', coalesce(v_agent.full_name, 'Agent')),
    p_idempotency_key,
    now()
  );

  v_response := jsonb_build_object(
    'success', true,
    'transaction_id', v_transaction_id,
    'reference', v_reference
  );

  return public._store_idempotent_response(
    p_agent_id,
    'cashin',
    p_idempotency_key,
    v_response
  );
end;
$$;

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
    jsonb_build_object('agent_name', coalesce(v_agent.full_name, 'Agent')),
    p_idempotency_key,
    now()
  );

  v_response := jsonb_build_object(
    'success', true,
    'transaction_id', v_transaction_id,
    'reference', v_reference
  );

  return public._store_idempotent_response(
    p_customer_id,
    'cashout',
    p_idempotency_key,
    v_response
  );
end;
$$;

create or replace function public.merchant_payment(
  p_customer_id uuid,
  p_merchant_qr_code text,
  p_amount numeric,
  p_pin_hash text,
  p_idempotency_key text,
  p_description text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_customer record;
  v_merchant record;
  v_customer_wallet record;
  v_merchant_wallet record;
  v_fee numeric := public._fee_for_transaction('payment', p_amount);
  v_total_debit numeric := p_amount + v_fee;
  v_reference text := public._tx_reference();
  v_transaction_id uuid := gen_random_uuid();
  v_cached_response jsonb;
  v_response jsonb;
  v_request_hash text;
  v_qr_candidate text := trim(coalesce(p_merchant_qr_code, ''));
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

  if v_qr_candidate = '' then
    raise exception 'QR marchand invalide';
  end if;

  if v_qr_candidate like 'merchant:%' then
    v_qr_candidate := split_part(v_qr_candidate, ':', 2);
  end if;

  select
    p.id,
    coalesce(nullif(m.business_name, ''), p.full_name, 'Marchand') as merchant_name,
    p.role,
    p.status
    into v_merchant
  from public.merchants m
  join public.profiles p on p.id = m.user_id
  where coalesce(m.qr_code, '') = trim(coalesce(p_merchant_qr_code, ''))
     or m.id::text = v_qr_candidate
     or m.user_id::text = v_qr_candidate
  limit 1;

  if not found and v_qr_candidate ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' then
    select id, coalesce(full_name, 'Marchand') as merchant_name, role, status
      into v_merchant
    from public.profiles
    where id = v_qr_candidate::uuid
      and role = 'merchant'
    limit 1;
  end if;

  if not found then
    raise exception 'Marchand introuvable';
  end if;

  if coalesce(v_merchant.status, 'active') <> 'active' then
    raise exception 'Compte marchand inactif';
  end if;

  if v_merchant.id = p_customer_id then
    raise exception 'Paiement vers le même compte interdit';
  end if;

  perform public._enforce_limits(p_customer_id, v_customer.kyc_tier, v_total_debit);

  v_request_hash := encode(
    digest(
      concat_ws(
        '|',
        p_customer_id::text,
        trim(coalesce(p_merchant_qr_code, '')),
        p_amount::text,
        coalesce(trim(p_description), '')
      ),
      'sha256'
    ),
    'hex'
  );

  v_cached_response := public._use_or_reserve_idempotency(
    p_customer_id,
    'payment',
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
    into v_merchant_wallet
  from public.wallets
  where user_id = v_merchant.id;

  if not found then
    raise exception 'Wallet marchand introuvable';
  end if;

  if v_customer_wallet.id::text <= v_merchant_wallet.id::text then
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_customer_wallet
    from public.wallets
    where id = v_customer_wallet.id
    for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_merchant_wallet
    from public.wallets
    where id = v_merchant_wallet.id
    for update;
  else
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_merchant_wallet
    from public.wallets
    where id = v_merchant_wallet.id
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
   where id = v_merchant_wallet.id;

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
    v_merchant.id,
    p_amount,
    v_fee,
    'XAF',
    'payment',
    'completed',
    nullif(trim(coalesce(p_description, '')), ''),
    jsonb_build_object('merchant_name', v_merchant.merchant_name),
    p_idempotency_key,
    now()
  );

  v_response := jsonb_build_object(
    'success', true,
    'transaction_id', v_transaction_id,
    'reference', v_reference,
    'merchant_name', v_merchant.merchant_name
  );

  return public._store_idempotent_response(
    p_customer_id,
    'payment',
    p_idempotency_key,
    v_response
  );
end;
$$;

revoke all on function public.transfer_funds(uuid, text, numeric, text, text, text) from public;
revoke all on function public.agent_cashin(uuid, text, numeric, text, text) from public;
revoke all on function public.agent_cashout(uuid, text, numeric, text, text) from public;
revoke all on function public.merchant_payment(uuid, text, numeric, text, text, text) from public;

grant execute on function public.transfer_funds(uuid, text, numeric, text, text, text) to authenticated;
grant execute on function public.agent_cashin(uuid, text, numeric, text, text) to authenticated;
grant execute on function public.agent_cashout(uuid, text, numeric, text, text) to authenticated;
grant execute on function public.merchant_payment(uuid, text, numeric, text, text, text) to authenticated;
