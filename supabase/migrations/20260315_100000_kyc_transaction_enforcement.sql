create or replace function public._latest_kyc_status(
  p_user_id uuid
) returns text
language sql
security definer
set search_path = public
stable
as $$
  select k.status
  from public.kyc_documents k
  where k.user_id = p_user_id
  order by k.created_at desc, k.updated_at desc
  limit 1;
$$;

create or replace function public._assert_kyc_transaction_access(
  p_user_id uuid,
  p_role text default null
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_role text;
  v_status text;
begin
  select coalesce(nullif(trim(p_role), ''), coalesce(role::text, 'user'))
    into v_role
  from public.profiles
  where id = p_user_id;

  if v_role is null then
    raise exception 'Utilisateur introuvable';
  end if;

  v_status := public._latest_kyc_status(p_user_id);

  case v_role
    when 'agent' then
      if v_status <> 'approved' then
        raise exception 'KYC agent en attente de validation';
      end if;
    when 'merchant' then
      if v_status <> 'approved' then
        raise exception 'KYC marchand en attente de validation';
      end if;
    else
      if v_status not in ('pending', 'approved') then
        raise exception 'KYC requis avant cette operation';
      end if;
  end case;
end;
$$;

create or replace function public._assert_agent_operational(
  p_agent_user_id uuid
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_agent record;
begin
  select status, is_active
    into v_agent
  from public.agents
  where user_id = p_agent_user_id
  limit 1;

  if not found then
    raise exception 'Fiche agent introuvable';
  end if;

  if coalesce(v_agent.status, 'pending') <> 'approved'
     or coalesce(v_agent.is_active, false) <> true then
    raise exception 'Compte agent non approuve';
  end if;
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

  perform public._assert_kyc_transaction_access(p_sender_id, v_sender.role::text);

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

create or replace function public.agent_lookup_cashin_customer(
  p_agent_id uuid,
  p_customer_phone text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_agent record;
  v_customer record;
  v_customer_role text;
begin
  if auth.uid() is distinct from p_agent_id then
    raise exception 'Operation non autorisee';
  end if;

  if coalesce(trim(p_customer_phone), '') = '' then
    raise exception 'Numero client manquant';
  end if;

  select id, full_name, phone, role, status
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

  perform public._assert_kyc_transaction_access(p_agent_id, v_agent.role::text);
  perform public._assert_agent_operational(p_agent_id);

  select id, full_name, phone, role, status
    into v_customer
  from public.profiles
  where phone = trim(p_customer_phone)
  limit 1;

  if not found then
    raise exception 'Aucun compte trouve pour ce numero';
  end if;

  if v_customer.id = p_agent_id then
    raise exception 'Depot vers le meme compte interdit';
  end if;

  v_customer_role := coalesce(v_customer.role::text, '');

  if v_customer_role not in ('user', 'client') then
    raise exception 'Ce numero ne correspond pas a un compte client';
  end if;

  return jsonb_build_object(
    'success', true,
    'customer_id', v_customer.id,
    'full_name', coalesce(nullif(v_customer.full_name, ''), trim(p_customer_phone)),
    'phone', v_customer.phone,
    'status', coalesce(v_customer.status::text, 'active'),
    'role', v_customer_role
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
  v_customer_role text;
  v_agent_wallet record;
  v_customer_wallet record;
  v_reference text := public._tx_reference();
  v_transaction_id uuid := gen_random_uuid();
  v_cached_response jsonb;
  v_response jsonb;
  v_request_hash text;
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

  if coalesce(v_agent.status, 'active') <> 'active' then
    raise exception 'Compte agent inactif';
  end if;

  perform public._assert_agent_operational(v_agent.id);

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

  select id, full_name, phone, role, status
    into v_customer
  from public.profiles
  where id = p_customer_id;

  if not found then
    raise exception 'Client introuvable';
  end if;

  if coalesce(v_customer.status::text, 'active') <> 'active' then
    raise exception 'Compte client inactif';
  end if;

  perform public._assert_kyc_transaction_access(p_customer_id, v_customer.role::text);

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

  perform public._assert_kyc_transaction_access(p_agent_id, v_agent.role::text);
  perform public._assert_agent_operational(p_agent_id);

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

  select id, full_name, phone, role, status, kyc_tier
    into v_customer
  from public.profiles
  where id = v_request.customer_id;

  if not found then
    raise exception 'Client introuvable';
  end if;

  if coalesce(v_customer.status::text, 'active') <> 'active' then
    raise exception 'Compte client inactif';
  end if;

  perform public._assert_kyc_transaction_access(
    v_request.customer_id,
    v_customer.role::text
  );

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
    jsonb_build_object('agent_name', coalesce(v_request.agent_name, 'Agent')),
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
    'completed_at', now()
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

  perform public._assert_kyc_transaction_access(p_customer_id, v_customer.role::text);

  if v_qr_candidate = '' then
    raise exception 'QR marchand invalide';
  end if;

  select
    p.id,
    coalesce(nullif(m.business_name, ''), p.full_name, 'Marchand') as merchant_name,
    p.role,
    p.status
    into v_merchant
  from public.merchants m
  join public.profiles p on p.id = m.user_id
  where m.qr_code = v_qr_candidate
    and m.is_active = true
    and m.status = 'approved'
  limit 1;

  if not found then
    raise exception 'Marchand non approuvé, inactif ou QR invalide';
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
        v_qr_candidate,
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
    id, reference, sender_id, receiver_id,
    amount, fees, currency, type, status,
    description, metadata, idempotency_key, created_at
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

grant execute on function public._latest_kyc_status(uuid) to authenticated;
grant execute on function public._assert_kyc_transaction_access(uuid, text) to authenticated;
grant execute on function public._assert_agent_operational(uuid) to authenticated;
