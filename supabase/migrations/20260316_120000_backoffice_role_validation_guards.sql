create or replace function public.admin_update_agent_status(
  p_agent_id  uuid,
  p_status    text,
  p_is_active boolean,
  p_reason    text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old_status text;
  v_old_is_active boolean;
  v_user_id uuid;
  v_kyc_status text;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  if p_status not in ('pending', 'approved', 'rejected') then
    raise exception 'Statut agent invalide';
  end if;

  if trim(coalesce(p_reason, '')) = '' then
    raise exception 'La raison est obligatoire';
  end if;

  if p_status in ('pending', 'rejected')
     and p_is_active is distinct from false then
    raise exception 'Un agent non approuvé doit être inactif';
  end if;

  select user_id, status, is_active
    into v_user_id, v_old_status, v_old_is_active
  from public.agents
  where id = p_agent_id
  for update;

  if not found then
    raise exception 'Agent introuvable';
  end if;

  if p_status = 'approved' then
    v_kyc_status := public._latest_kyc_status(v_user_id);
    if v_kyc_status <> 'approved' then
      raise exception 'Le KYC agent doit être approuvé avant validation du compte';
    end if;
  end if;

  update public.agents
     set status = p_status,
         is_active = p_is_active,
         updated_at = now()
   where id = p_agent_id;

  perform public._backoffice_audit(
    'update_agent_status',
    'agent',
    p_agent_id::text,
    null,
    jsonb_build_object(
      'old_status', v_old_status,
      'new_status', p_status,
      'old_is_active', v_old_is_active,
      'new_is_active', p_is_active,
      'reason', p_reason
    )
  );

  return jsonb_build_object(
    'success', true,
    'agent_id', p_agent_id,
    'status', p_status,
    'is_active', p_is_active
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
  v_user_id uuid;
  v_kyc_status text;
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

  select user_id, status, is_active
    into v_user_id, v_old_status, v_old_is_active
  from public.merchants
  where id = p_merchant_id
  for update;

  if not found then
    raise exception 'Marchand introuvable';
  end if;

  if p_status = 'approved' then
    v_kyc_status := public._latest_kyc_status(v_user_id);
    if v_kyc_status <> 'approved' then
      raise exception 'Le KYC marchand doit être approuvé avant validation du compte';
    end if;
  end if;

  update public.merchants
     set status = p_status,
         is_active = p_is_active,
         updated_at = now()
   where id = p_merchant_id;

  perform public._backoffice_audit(
    'update_merchant_status',
    'merchant',
    p_merchant_id::text,
    null,
    jsonb_build_object(
      'old_status', v_old_status,
      'new_status', p_status,
      'old_is_active', v_old_is_active,
      'new_is_active', p_is_active,
      'reason', p_reason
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

revoke all on function public.admin_update_agent_status(uuid, text, boolean, text) from public;
revoke all on function public.admin_update_merchant_status(uuid, text, boolean, text) from public;

grant execute on function public.admin_update_agent_status(uuid, text, boolean, text) to authenticated;
grant execute on function public.admin_update_merchant_status(uuid, text, boolean, text) to authenticated;
