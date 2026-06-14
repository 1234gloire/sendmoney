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

revoke all on function public.agent_lookup_cashin_customer(uuid, text) from public;
revoke all on function public.agent_cashin(uuid, text, numeric, text, text) from public;

grant execute on function public.agent_lookup_cashin_customer(uuid, text) to authenticated;
grant execute on function public.agent_cashin(uuid, text, numeric, text, text) to authenticated;
