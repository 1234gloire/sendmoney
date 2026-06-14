-- Migration: admin peut modifier le taux de commission d'un agent

create or replace function public.admin_update_agent_commission(
  p_agent_id       uuid,
  p_commission_rate numeric,
  p_reason          text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_agent  record;
  v_actor  record;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  if p_commission_rate is null or p_commission_rate < 0 or p_commission_rate > 20 then
    raise exception 'Taux de commission invalide (0–20 %%)';
  end if;

  select a.id, a.user_id, a.shop_name, a.commission_rate
    into v_agent
  from public.agents a
  where a.id = p_agent_id;

  if not found then
    raise exception 'Agent introuvable';
  end if;

  select id, full_name, role into v_actor
  from public.profiles
  where id = auth.uid();

  update public.agents
     set commission_rate = p_commission_rate,
         updated_at      = now()
   where id = p_agent_id;

  -- Audit
  insert into public.audit_logs (action, entity_type, entity_id, actor_id, metadata)
  values (
    'update_commission',
    'agent',
    p_agent_id::text,
    auth.uid(),
    jsonb_build_object(
      'agent_name',  v_agent.shop_name,
      'old_rate',    v_agent.commission_rate,
      'new_rate',    p_commission_rate,
      'reason',      p_reason,
      'actor_name',  v_actor.full_name
    )
  );

  return jsonb_build_object(
    'success',        true,
    'agent_id',       p_agent_id,
    'new_commission', p_commission_rate
  );
end;
$$;

revoke all on function public.admin_update_agent_commission(uuid, numeric, text) from public;
grant execute on function public.admin_update_agent_commission(uuid, numeric, text) to authenticated;
