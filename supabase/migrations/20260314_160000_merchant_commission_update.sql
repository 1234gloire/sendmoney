-- Migration: admin peut modifier le taux de commission d'un marchand

create or replace function public.admin_update_merchant_commission(
  p_merchant_id    uuid,
  p_commission_rate numeric,
  p_reason         text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_merchant record;
  v_actor    record;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  if p_commission_rate is null or p_commission_rate < 0 or p_commission_rate > 20 then
    raise exception 'Taux de commission invalide (0-20 %%)';
  end if;

  select id, user_id, business_name, commission_rate
    into v_merchant
  from public.merchants
  where id = p_merchant_id;

  if not found then
    raise exception 'Marchand introuvable';
  end if;

  select id, full_name, role into v_actor
  from public.profiles
  where id = auth.uid();

  update public.merchants
     set commission_rate = p_commission_rate,
         updated_at      = now()
   where id = p_merchant_id;

  -- Audit
  insert into public.audit_logs (action, entity_type, entity_id, actor_id, metadata)
  values (
    'update_commission',
    'merchant',
    p_merchant_id::text,
    auth.uid(),
    jsonb_build_object(
      'merchant_name',   v_merchant.business_name,
      'old_rate',        v_merchant.commission_rate,
      'new_rate',        p_commission_rate,
      'reason',          p_reason,
      'actor_name',      v_actor.full_name
    )
  );

  return jsonb_build_object(
    'success',         true,
    'merchant_id',     p_merchant_id,
    'new_commission',  p_commission_rate
  );
end;
$$;

revoke all on function public.admin_update_merchant_commission(uuid, numeric, text) from public;
grant execute on function public.admin_update_merchant_commission(uuid, numeric, text) to authenticated;
