-- =============================================================================
-- FIX ZERO AGENT COMMISSION RATE
-- =============================================================================
-- Certains profils agents existants peuvent avoir commission_rate = 0.
-- Résultat:
-- - commission_balance reste à 0
-- - commission du jour côté app reste à 0
--
-- Ce correctif:
-- 1. normalise commission_rate à 0.5% quand la valeur est nulle ou <= 0
-- 2. durcit le helper _credit_agent_commission pour appliquer ce fallback
-- 3. backfill les transactions cashin/cashout finalisées dont la commission
--    est absente ou à 0, sans doubler les commissions déjà positives
-- =============================================================================

update public.agents
   set commission_rate = 0.5000,
       updated_at = now()
 where commission_rate is null
    or commission_rate <= 0;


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

  select case
           when coalesce(a.commission_rate, 0) <= 0 then 0.5
           else a.commission_rate
         end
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


with eligible as (
  select
    t.id as transaction_id,
    a.user_id as agent_user_id,
    round(
      t.amount *
      (case when coalesce(a.commission_rate, 0) <= 0 then 0.5 else a.commission_rate end)
      / 100,
      2
    ) as commission
  from public.transactions t
  join public.agents a
    on (
      (t.type::text = 'cashin' and t.sender_id = a.user_id)
      or
      (t.type::text = 'cashout' and t.receiver_id = a.user_id)
    )
  where t.status::text = 'completed'
    and t.type::text in ('cashin', 'cashout')
    and coalesce(
      case
        when coalesce(t.metadata ->> 'agent_commission', '') ~ '^-?[0-9]+(\.[0-9]+)?$'
          then (t.metadata ->> 'agent_commission')::numeric
        else null
      end,
      0
    ) <= 0
),
marked as (
  update public.transactions t
     set metadata = coalesce(t.metadata, '{}'::jsonb) || jsonb_build_object(
       'agent_commission', eligible.commission,
       'agent_commission_repaired', true
     )
    from eligible
   where t.id = eligible.transaction_id
     and eligible.commission > 0
  returning eligible.agent_user_id, eligible.commission
)
update public.agents a
   set commission_balance = a.commission_balance + repairs.total_commission,
       updated_at = now()
  from (
    select
      agent_user_id,
      sum(commission) as total_commission
    from marked
    group by agent_user_id
  ) repairs
 where a.user_id = repairs.agent_user_id;
