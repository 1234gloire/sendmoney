-- ============================================================================
-- Fix 1 : supprimer l'ancienne surcharge support_search_users(text, int, int)
-- La version 5-params avec default null couvre déjà le cas 3-params.
-- PostgREST (PGRST203) ne peut pas résoudre l'ambiguïté tant que les deux coexistent.
-- ============================================================================
drop function if exists public.support_search_users(text, int, int);

-- ============================================================================
-- Fix 2 : support_list_transactions — cast ::text sur les colonnes enum
-- transactions.type   est transaction_type (enum)
-- transactions.status est transaction_status (enum)
-- Comparer un enum à du texte sans cast lève 42883 (operator does not exist)
-- ============================================================================
create or replace function public.support_list_transactions(
  p_page      int         default 1,
  p_limit     int         default 20,
  p_user_id   uuid        default null,
  p_type      text        default null,
  p_status    text        default null,
  p_date_from timestamptz default null,
  p_date_to   timestamptz default null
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
  if not public._is_backoffice() then
    raise exception 'Accès non autorisé';
  end if;

  select count(*)
    into v_total
  from public.transactions tx
  where
    (p_user_id   is null or tx.sender_id   = p_user_id or tx.receiver_id = p_user_id)
    and (p_type   is null or tx.type::text  = p_type)
    and (p_status is null or tx.status::text = p_status)
    and (p_date_from is null or tx.created_at >= p_date_from)
    and (p_date_to   is null or tx.created_at <= p_date_to);

  select jsonb_agg(row_to_json(t))
    into v_rows
  from (
    select
      tx.id,
      tx.reference,
      tx.type,
      tx.status,
      tx.amount,
      tx.fees,
      tx.currency,
      tx.description,
      tx.created_at,
      sp.full_name as sender_name,
      sp.phone     as sender_phone,
      rp.full_name as receiver_name,
      rp.phone     as receiver_phone
    from public.transactions tx
    left join public.profiles sp on sp.id = tx.sender_id
    left join public.profiles rp on rp.id = tx.receiver_id
    where
      (p_user_id   is null or tx.sender_id   = p_user_id or tx.receiver_id = p_user_id)
      and (p_type   is null or tx.type::text  = p_type)
      and (p_status is null or tx.status::text = p_status)
      and (p_date_from is null or tx.created_at >= p_date_from)
      and (p_date_to   is null or tx.created_at <= p_date_to)
    order by tx.created_at desc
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

-- ============================================================================
-- Fix 3 : admin_list_agents — cast ::text sur agents.status (enum)
-- ============================================================================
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
    and (p_is_active is null or a.is_active = p_is_active);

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
      a.created_at,
      w.balance
    from public.agents a
    join public.profiles p on p.id = a.user_id
    left join public.wallets w on w.user_id = a.user_id
    where
      (p_status    is null or a.status::text = p_status)
      and (p_is_active is null or a.is_active = p_is_active)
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

-- ============================================================================
-- Fix 4 : admin_get_dashboard_stats — cast ::text sur tous les enums
-- transactions.type (transaction_type), transactions.status (transaction_status)
-- profiles.role (user_role), profiles.status (user_status)
-- ============================================================================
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
        'pending', count(*) filter (where is_active = false)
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
