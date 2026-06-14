create table if not exists public.cashout_requests (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references auth.users (id) on delete cascade,
  request_id text not null unique,
  code text not null,
  qr_payload text not null,
  amount numeric(18, 2),
  fee numeric(18, 2) not null default 0,
  total_debit numeric(18, 2) not null default 0,
  status text not null default 'pending',
  agent_id uuid references auth.users (id) on delete set null,
  agent_name text,
  agent_phone text,
  transaction_id uuid,
  transaction_reference text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  expires_at timestamptz not null,
  prepared_at timestamptz,
  used_at timestamptz,
  cancelled_at timestamptz
);

alter table public.cashout_requests enable row level security;

alter table if exists public.cashout_requests
  add column if not exists fee numeric(18, 2) not null default 0,
  add column if not exists total_debit numeric(18, 2) not null default 0,
  add column if not exists status text not null default 'pending',
  add column if not exists agent_id uuid,
  add column if not exists agent_name text,
  add column if not exists agent_phone text,
  add column if not exists transaction_id uuid,
  add column if not exists transaction_reference text,
  add column if not exists updated_at timestamptz not null default now(),
  add column if not exists prepared_at timestamptz,
  add column if not exists used_at timestamptz,
  add column if not exists cancelled_at timestamptz;

create index if not exists idx_cashout_requests_request_id
  on public.cashout_requests (request_id);
create unique index if not exists idx_cashout_requests_qr_payload
  on public.cashout_requests (qr_payload);
create index if not exists idx_cashout_requests_status_expires_at
  on public.cashout_requests (status, expires_at);
create index if not exists idx_cashout_requests_customer_status
  on public.cashout_requests (customer_id, status, created_at desc);

create or replace function public._expire_cashout_requests(
  p_request_id text default null
) returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.cashout_requests
     set status = 'expired',
         updated_at = now()
   where status in ('pending', 'awaiting_customer_confirmation')
     and expires_at <= now()
     and (p_request_id is null or request_id = p_request_id);
end;
$$;

create or replace function public.create_cashout_request(
  p_customer_id uuid,
  p_request_id text,
  p_code text,
  p_qr_payload text,
  p_expires_at timestamptz
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_customer record;
  v_request record;
begin
  if auth.uid() is distinct from p_customer_id then
    raise exception 'Operation non autorisee';
  end if;

  if coalesce(trim(p_request_id), '') = '' then
    raise exception 'Identifiant de demande manquant';
  end if;

  if coalesce(trim(p_code), '') = '' then
    raise exception 'Code de retrait manquant';
  end if;

  if coalesce(trim(p_qr_payload), '') = '' then
    raise exception 'QR de retrait invalide';
  end if;

  if p_expires_at is null or p_expires_at <= now() then
    raise exception 'Expiration de retrait invalide';
  end if;

  if p_expires_at > now() + interval '5 minutes' then
    raise exception 'Expiration de retrait trop lointaine';
  end if;

  select id, full_name, phone, status
    into v_customer
  from public.profiles
  where id = p_customer_id;

  if not found then
    raise exception 'Client introuvable';
  end if;

  if coalesce(v_customer.status::text, 'active') <> 'active' then
    raise exception 'Compte client inactif';
  end if;

  perform public._expire_cashout_requests();

  update public.cashout_requests
     set status = 'cancelled',
         cancelled_at = now(),
         updated_at = now()
   where customer_id = p_customer_id
     and status = 'pending'
     and request_id <> p_request_id;

  insert into public.cashout_requests (
    customer_id,
    request_id,
    code,
    qr_payload,
    status,
    expires_at
  )
  values (
    p_customer_id,
    trim(p_request_id),
    trim(p_code),
    trim(p_qr_payload),
    'pending',
    p_expires_at
  )
  on conflict (request_id) do nothing;

  select *
    into v_request
  from public.cashout_requests
  where request_id = trim(p_request_id);

  if not found then
    raise exception 'Impossible de creer la demande de retrait';
  end if;

  if v_request.customer_id is distinct from p_customer_id then
    raise exception 'Identifiant de demande deja utilise';
  end if;

  if v_request.qr_payload <> trim(p_qr_payload) or v_request.code <> trim(p_code) then
    raise exception 'Identifiant de demande deja utilise';
  end if;

  return jsonb_build_object(
    'success', true,
    'request_id', v_request.request_id,
    'status', v_request.status,
    'expires_at', v_request.expires_at,
    'code', v_request.code
  );
end;
$$;

create or replace function public.prepare_cashout_request(
  p_agent_id uuid,
  p_qr_payload text,
  p_amount numeric,
  p_pin_hash text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_agent record;
  v_customer record;
  v_request record;
  v_customer_wallet record;
  v_fee numeric;
  v_total numeric;
begin
  if auth.uid() is distinct from p_agent_id then
    raise exception 'Operation non autorisee';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Montant invalide';
  end if;

  if coalesce(trim(p_qr_payload), '') = '' then
    raise exception 'QR de retrait invalide';
  end if;

  select id, full_name, phone, role, status, pin_hash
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
    raise exception 'Ce compte n''est pas autorise a traiter un retrait QR';
  end if;

  if coalesce(v_agent.pin_hash, '') = '' or v_agent.pin_hash <> p_pin_hash then
    raise exception 'PIN incorrect';
  end if;

  perform public._expire_cashout_requests();

  select *
    into v_request
  from public.cashout_requests
  where qr_payload = trim(p_qr_payload)
  for update;

  if not found then
    raise exception 'Demande de retrait introuvable';
  end if;

  if v_request.status = 'completed' then
    return jsonb_build_object(
      'success', true,
      'request_id', v_request.request_id,
      'status', v_request.status,
      'customer_id', v_request.customer_id,
      'agent_id', v_request.agent_id,
      'amount', v_request.amount,
      'fee', v_request.fee,
      'total_debit', v_request.total_debit,
      'reference', v_request.transaction_reference,
      'expires_at', v_request.expires_at
    );
  end if;

  if v_request.status = 'awaiting_customer_confirmation' then
    if v_request.agent_id is distinct from p_agent_id then
      raise exception 'Cette demande est deja en cours de traitement';
    end if;

    if coalesce(v_request.amount, 0) <> p_amount then
      raise exception 'Cette demande a deja ete preparee avec un autre montant';
    end if;
  elsif v_request.status <> 'pending' then
    raise exception 'Cette demande de retrait n''est plus disponible';
  end if;

  if v_request.expires_at <= now() then
    update public.cashout_requests
       set status = 'expired',
           updated_at = now()
     where id = v_request.id;
    raise exception 'Le QR de retrait a expire';
  end if;

  select id, full_name, phone, status, kyc_tier
    into v_customer
  from public.profiles
  where id = v_request.customer_id;

  if not found then
    raise exception 'Client introuvable';
  end if;

  if coalesce(v_customer.status::text, 'active') <> 'active' then
    raise exception 'Compte client inactif';
  end if;

  v_fee := public._fee_for_transaction('cashout', p_amount);
  v_total := p_amount + v_fee;

  perform public._enforce_limits(
    v_request.customer_id,
    v_customer.kyc_tier::text,
    v_total
  );

  select id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_customer_wallet
  from public.wallets
  where user_id = v_request.customer_id;

  if not found then
    raise exception 'Wallet client introuvable';
  end if;

  if (coalesce(v_customer_wallet.balance, 0) - coalesce(v_customer_wallet.locked_balance, 0)) < v_total then
    raise exception 'Solde insuffisant';
  end if;

  update public.cashout_requests
     set amount = p_amount,
         fee = v_fee,
         total_debit = v_total,
         agent_id = p_agent_id,
         agent_name = coalesce(v_agent.full_name, 'Agent'),
         agent_phone = v_agent.phone,
         status = 'awaiting_customer_confirmation',
         prepared_at = now(),
         expires_at = now() + interval '90 seconds',
         updated_at = now()
   where id = v_request.id;

  return jsonb_build_object(
    'success', true,
    'request_id', v_request.request_id,
    'status', 'awaiting_customer_confirmation',
    'customer_id', v_request.customer_id,
    'customer_name', coalesce(v_customer.full_name, 'Client'),
    'customer_phone', v_customer.phone,
    'agent_id', p_agent_id,
    'agent_name', coalesce(v_agent.full_name, 'Agent'),
    'agent_phone', v_agent.phone,
    'amount', p_amount,
    'fee', v_fee,
    'total_debit', v_total,
    'expires_at', now() + interval '90 seconds'
  );
end;
$$;

create or replace function public.get_cashout_request_status(
  p_request_id text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_request record;
  v_customer record;
  v_agent record;
begin
  if coalesce(trim(p_request_id), '') = '' then
    raise exception 'Identifiant de demande manquant';
  end if;

  perform public._expire_cashout_requests(trim(p_request_id));

  select *
    into v_request
  from public.cashout_requests
  where request_id = trim(p_request_id);

  if not found then
    raise exception 'Demande de retrait introuvable';
  end if;

  if auth.uid() is distinct from v_request.customer_id
     and (v_request.agent_id is null or auth.uid() is distinct from v_request.agent_id) then
    raise exception 'Operation non autorisee';
  end if;

  select full_name, phone
    into v_customer
  from public.profiles
  where id = v_request.customer_id;

  if v_request.agent_id is not null then
    select full_name, phone
      into v_agent
    from public.profiles
    where id = v_request.agent_id;
  end if;

  return jsonb_build_object(
    'success', true,
    'request_id', v_request.request_id,
    'status', v_request.status,
    'amount', v_request.amount,
    'fee', v_request.fee,
    'total_debit', v_request.total_debit,
    'expires_at', v_request.expires_at,
    'prepared_at', v_request.prepared_at,
    'used_at', v_request.used_at,
    'reference', v_request.transaction_reference,
    'transaction_id', v_request.transaction_id,
    'customer_id', v_request.customer_id,
    'customer_name', coalesce(v_customer.full_name, 'Client'),
    'customer_phone', v_customer.phone,
    'agent_id', v_request.agent_id,
    'agent_name', coalesce(v_request.agent_name, v_agent.full_name),
    'agent_phone', coalesce(v_request.agent_phone, v_agent.phone)
  );
end;
$$;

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

  select id, full_name, phone, status, pin_hash, kyc_tier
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
    v_request.fee,
    'XAF',
    'cashout',
    'completed',
    'Retrait QR',
    jsonb_build_object(
      'agent_name', coalesce(v_agent.full_name, 'Agent'),
      'cashout_request_id', v_request.id::text,
      'method', 'qr'
    ),
    v_request.request_id,
    now()
  );

  update public.cashout_requests
     set status = 'completed',
         transaction_id = v_transaction_id,
         transaction_reference = v_reference,
         used_at = now(),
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
    'agent_name', coalesce(v_agent.full_name, 'Agent'),
    'agent_phone', v_agent.phone,
    'completed_at', now()
  );
end;
$$;

revoke all on function public.create_cashout_request(uuid, text, text, text, timestamptz) from public;
revoke all on function public.prepare_cashout_request(uuid, text, numeric, text) from public;
revoke all on function public.get_cashout_request_status(text) from public;
revoke all on function public.confirm_cashout_request(uuid, text, text) from public;

grant execute on function public.create_cashout_request(uuid, text, text, text, timestamptz) to authenticated;
grant execute on function public.prepare_cashout_request(uuid, text, numeric, text) to authenticated;
grant execute on function public.get_cashout_request_status(text) to authenticated;
grant execute on function public.confirm_cashout_request(uuid, text, text) to authenticated;
