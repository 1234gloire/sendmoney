-- Ajoute commission_rate dans la réponse de admin_list_agents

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
    and (p_is_active is null or a.is_active  = p_is_active);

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
      a.commission_rate,
      a.status,
      a.is_active,
      kd.status as kyc_status,
      a.created_at,
      w.balance
    from public.agents a
    join public.profiles p on p.id = a.user_id
    left join public.wallets w on w.user_id = a.user_id
    left join lateral (
      select k.status
      from public.kyc_documents k
      where k.user_id = a.user_id
      order by k.created_at desc, k.updated_at desc
      limit 1
    ) kd on true
    where
      (p_status    is null or a.status::text = p_status)
      and (p_is_active is null or a.is_active  = p_is_active)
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

revoke all on function public.admin_list_agents(int, int, text, boolean) from public;
grant execute on function public.admin_list_agents(int, int, text, boolean) to authenticated;
