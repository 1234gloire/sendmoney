-- Migration: verrouiller merchant_payment sur merchants.qr_code strict
-- Avant : 4 chemins de lookup (qr_code exact, m.id UUID, m.user_id UUID, profiles direct)
-- Après : 1 seul chemin — merchants.qr_code exact + is_active = true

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

  -- Vérifier le client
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

  -- Validation format QR
  if v_qr_candidate = '' then
    raise exception 'QR marchand invalide';
  end if;

  -- Lookup strict : uniquement via merchants.qr_code + fiche active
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
  limit 1;

  if not found then
    raise exception 'Marchand introuvable ou QR invalide';
  end if;

  if coalesce(v_merchant.status, 'active') <> 'active' then
    raise exception 'Compte marchand inactif';
  end if;

  if v_merchant.id = p_customer_id then
    raise exception 'Paiement vers le même compte interdit';
  end if;

  perform public._enforce_limits(p_customer_id, v_customer.kyc_tier, v_total_debit);

  -- Idempotence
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

  -- Wallets (verrouillage ordonné anti-deadlock)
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

  -- Débiter client, créditer marchand
  update public.wallets
     set balance = balance - v_total_debit,
         updated_at = now()
   where id = v_customer_wallet.id;

  update public.wallets
     set balance = balance + p_amount,
         updated_at = now()
   where id = v_merchant_wallet.id;

  -- Enregistrer la transaction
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

revoke all on function public.merchant_payment(uuid, text, numeric, text, text, text) from public;
grant execute on function public.merchant_payment(uuid, text, numeric, text, text, text) to authenticated;
