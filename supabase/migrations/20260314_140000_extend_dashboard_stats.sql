-- Migration: étendre admin_get_dashboard_stats avec métriques métier
-- Ajouts : new_users_today, pending agents, pending merchants,
--          today_failed, breakdown par type de transaction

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
        'active',  count(*) filter (where is_active = true),
        'pending', count(*) filter (where is_active = false)
      )
      from public.merchants
    ),
    'transactions', (
      select jsonb_build_object(
        'today_count',    count(*) filter (where created_at::date = v_today),
        'today_volume',   coalesce(sum(amount)   filter (where created_at::date = v_today and status::text = 'completed'), 0),
        'today_fees',     coalesce(sum(fees)     filter (where created_at::date = v_today and status::text = 'completed'), 0),
        'today_failed',   count(*)               filter (where created_at::date = v_today and status::text = 'failed'),
        'today_transfer', count(*)               filter (where created_at::date = v_today and type::text = 'transfer'  and status::text = 'completed'),
        'today_deposit',  count(*)               filter (where created_at::date = v_today and type::text = 'cashin'    and status::text = 'completed'),
        'today_cashout',  count(*)               filter (where created_at::date = v_today and type::text = 'cashout'   and status::text = 'completed'),
        'today_payment',  count(*)               filter (where created_at::date = v_today and type::text = 'payment'   and status::text = 'completed'),
        'total_volume',   coalesce(sum(amount)   filter (where status::text = 'completed'), 0),
        'total_fees',     coalesce(sum(fees)     filter (where status::text = 'completed'), 0)
      )
      from public.transactions
    )
  );
end;
$$;
