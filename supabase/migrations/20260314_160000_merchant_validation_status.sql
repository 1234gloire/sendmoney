alter table if exists public.merchants
  add column if not exists status text;

update public.merchants
   set status = case
     when coalesce(is_active, false) = true then 'approved'
     else 'pending'
   end
 where status is null
    or trim(status) = '';

update public.merchants
   set status = 'pending'
 where status not in ('pending', 'approved', 'rejected', 'suspended');

alter table if exists public.merchants
  alter column status set default 'pending';

alter table if exists public.merchants
  alter column status set not null;

create index if not exists idx_merchants_status on public.merchants (status);

create or replace function public.admin_list_merchants(
  p_page      int default 1,
  p_limit     int default 20,
  p_search    text default '',
  p_is_active boolean default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  return public.admin_list_merchants(
    p_page,
    p_limit,
    p_search,
    null,
    p_is_active
  );
end;
$$;

create or replace function public.admin_list_merchants(
  p_page      int default 1,
  p_limit     int default 20,
  p_search    text default '',
  p_status    text default null,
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
      or m.status = trim(p_status)
    )
    and (
      trim(coalesce(p_search, '')) = ''
      or m.business_name ilike '%' || trim(p_search) || '%'
      or p.phone         ilike '%' || trim(p_search) || '%'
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
      m.commission_rate,
      m.qr_code,
      m.is_active,
      m.created_at,
      w.balance
    from public.merchants m
    join public.profiles p on p.id = m.user_id
    left join public.wallets w on w.user_id = m.user_id
    where
      (p_is_active is null or m.is_active = p_is_active)
      and (
        trim(coalesce(p_status, '')) = ''
        or m.status = trim(p_status)
      )
      and (
        trim(coalesce(p_search, '')) = ''
        or m.business_name ilike '%' || trim(p_search) || '%'
        or p.phone         ilike '%' || trim(p_search) || '%'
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

create or replace function public.admin_update_merchant_status(
  p_merchant_id uuid,
  p_is_active   boolean,
  p_reason      text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  return public.admin_update_merchant_status(
    p_merchant_id,
    case
      when p_is_active then 'approved'
      else 'suspended'
    end,
    p_is_active,
    p_reason
  );
end;
$$;

create or replace function public.admin_update_merchant_status(
  p_merchant_id uuid,
  p_status      text,
  p_is_active   boolean,
  p_reason      text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old_status text;
  v_old_is_active boolean;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  if trim(coalesce(p_reason, '')) = '' then
    raise exception 'La raison est obligatoire';
  end if;

  if p_status not in ('pending', 'approved', 'rejected', 'suspended') then
    raise exception 'Statut marchand invalide';
  end if;

  if p_status = 'approved' and p_is_active is distinct from true then
    raise exception 'Un marchand approuvé doit être actif';
  end if;

  if p_status in ('pending', 'rejected', 'suspended')
     and p_is_active is distinct from false then
    raise exception 'Ce statut marchand doit être inactif';
  end if;

  select status, is_active
    into v_old_status, v_old_is_active
  from public.merchants
  where id = p_merchant_id
  for update;

  if not found then
    raise exception 'Marchand introuvable';
  end if;

  update public.merchants
     set status     = p_status,
         is_active  = p_is_active,
         updated_at = now()
   where id = p_merchant_id;

  perform public._backoffice_audit(
    'update_merchant_status', 'merchant', p_merchant_id::text, null,
    jsonb_build_object(
      'old_status',    v_old_status,
      'new_status',    p_status,
      'old_is_active', v_old_is_active,
      'new_is_active', p_is_active,
      'reason',        p_reason
    )
  );

  return jsonb_build_object(
    'success', true,
    'merchant_id', p_merchant_id,
    'status', p_status,
    'is_active', p_is_active
  );
end;
$$;

create or replace function public.admin_get_dashboard_stats()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_today date := current_date;
begin
  if (select role from public.profiles where id = auth.uid()) not in ('admin', 'support') then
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
        'active',  count(*) filter (where status = 'approved' and is_active = true),
        'pending', count(*) filter (where status = 'pending')
      )
      from public.merchants
    ),
    'transactions', (
      select jsonb_build_object(
        'today_count',    count(*) filter (where created_at::date = v_today),
        'today_volume',   coalesce(sum(amount)   filter (where created_at::date = v_today and status::text = 'completed'), 0),
        'today_fees',     coalesce(sum(fees)     filter (where created_at::date = v_today and status::text = 'completed'), 0),
        'today_failed',   count(*)               filter (where created_at::date = v_today and status::text = 'failed'),
        'today_transfer', count(*)               filter (where created_at::date = v_today and type::text = 'transfer' and status::text = 'completed'),
        'today_deposit',  count(*)               filter (where created_at::date = v_today and type::text = 'cashin' and status::text = 'completed'),
        'today_cashout',  count(*)               filter (where created_at::date = v_today and type::text = 'cashout' and status::text = 'completed'),
        'today_payment',  count(*)               filter (where created_at::date = v_today and type::text = 'payment' and status::text = 'completed'),
        'total_volume',   coalesce(sum(amount)   filter (where status::text = 'completed'), 0),
        'total_fees',     coalesce(sum(fees)     filter (where status::text = 'completed'), 0)
      )
      from public.transactions
    )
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

revoke all on function public.admin_list_merchants(int, int, text, boolean) from public;
revoke all on function public.admin_list_merchants(int, int, text, text, boolean) from public;
revoke all on function public.admin_update_merchant_status(uuid, boolean, text) from public;
revoke all on function public.admin_update_merchant_status(uuid, text, boolean, text) from public;
revoke all on function public.merchant_payment(uuid, text, numeric, text, text, text) from public;

grant execute on function public.admin_list_merchants(int, int, text, boolean) to authenticated;
grant execute on function public.admin_list_merchants(int, int, text, text, boolean) to authenticated;
grant execute on function public.admin_update_merchant_status(uuid, boolean, text) to authenticated;
grant execute on function public.admin_update_merchant_status(uuid, text, boolean, text) to authenticated;
grant execute on function public.merchant_payment(uuid, text, numeric, text, text, text) to authenticated;
