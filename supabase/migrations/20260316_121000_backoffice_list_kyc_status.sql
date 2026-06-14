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
    (p_status is null or a.status::text = p_status)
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
      public._latest_kyc_status(a.user_id) as kyc_status,
      a.created_at,
      w.balance
    from public.agents a
    join public.profiles p on p.id = a.user_id
    left join public.wallets w on w.user_id = a.user_id
    where
      (p_status is null or a.status::text = p_status)
      and (p_is_active is null or a.is_active = p_is_active)
    order by a.created_at desc
    limit v_limit
    offset v_offset
  ) t;

  return jsonb_build_object(
    'data', coalesce(v_rows, '[]'::jsonb),
    'total', v_total,
    'page', greatest(p_page, 1),
    'limit', v_limit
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
      or p.phone ilike '%' || trim(p_search) || '%'
      or m.public_code ilike '%' || trim(p_search) || '%'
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
      m.public_code,
      m.commission_rate,
      m.qr_code,
      m.is_active,
      public._latest_kyc_status(m.user_id) as kyc_status,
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
        or p.phone ilike '%' || trim(p_search) || '%'
        or m.public_code ilike '%' || trim(p_search) || '%'
      )
    order by m.created_at desc
    limit v_limit
    offset v_offset
  ) t;

  return jsonb_build_object(
    'data', coalesce(v_rows, '[]'::jsonb),
    'total', v_total,
    'page', greatest(p_page, 1),
    'limit', v_limit
  );
end;
$$;

revoke all on function public.admin_list_agents(int, int, text, boolean) from public;
revoke all on function public.admin_list_merchants(int, int, text, text, boolean) from public;

grant execute on function public.admin_list_agents(int, int, text, boolean) to authenticated;
grant execute on function public.admin_list_merchants(int, int, text, text, boolean) to authenticated;
