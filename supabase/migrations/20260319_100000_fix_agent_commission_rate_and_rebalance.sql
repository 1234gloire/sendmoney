-- =============================================================================
-- FIX AGENT COMMISSION RATE (0.0010 → 0.5000) + REBALANCE commission_balance
-- =============================================================================
-- Problème : commission_rate était 0.0010 (= 0.001%) au lieu de 0.5000 (= 0.5%)
-- Les commissions enregistrées sont donc 500x trop faibles.
-- Ce script :
--   1. Corrige commission_rate sur tous les agents
--   2. Remet commission_balance à 0
--   3. Recalcule commission_balance depuis toutes les transactions complétées
-- =============================================================================

-- 1. Corriger le taux pour tous les agents
update public.agents
   set commission_rate = 0.5000,
       updated_at      = now()
 where commission_rate < 0.1;   -- attrape 0.0010 sans toucher un taux légitimement élevé

-- 2. Remettre commission_balance à 0 (on va tout recalculer proprement)
update public.agents
   set commission_balance = 0,
       updated_at         = now();

-- 3. Recalculer commission_balance depuis l'historique complet
--    cashin  → agent = sender_id
--    cashout → agent = receiver_id
with earned as (
  select
    a.user_id                                                   as agent_user_id,
    sum(round(t.amount * a.commission_rate / 100, 2))           as total_commission
  from public.transactions t
  join public.agents a
    on (
         (t.type::text = 'cashin'  and t.sender_id   = a.user_id)
      or (t.type::text = 'cashout' and t.receiver_id = a.user_id)
    )
  where t.status::text = 'completed'
  group by a.user_id
)
update public.agents ag
   set commission_balance = earned.total_commission,
       updated_at         = now()
  from earned
 where ag.user_id = earned.agent_user_id;

-- 4. Corriger aussi les métadonnées des transactions (optionnel, pour cohérence backoffice)
update public.transactions t
   set metadata = coalesce(t.metadata, '{}'::jsonb) || jsonb_build_object(
     'agent_commission',
     round(
       t.amount *
       (select coalesce(a.commission_rate, 0.5) from public.agents a
         where (t.type::text = 'cashin'  and a.user_id = t.sender_id)
            or (t.type::text = 'cashout' and a.user_id = t.receiver_id)
        limit 1)
       / 100,
       2
     )
   )
 where t.status::text = 'completed'
   and t.type::text in ('cashin', 'cashout');
