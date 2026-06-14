-- Migration: add role and status filters to support_search_users

create or replace function public.support_search_users(
  p_query  text,
  p_page   int  default 1,
  p_limit  int  default 20,
  p_role   text default null,
  p_status text default null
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
    raise exception 'Acces non autorise';
  end if;

  select count(*)
    into v_total
  from public.profiles p
  left join public.wallets w on w.user_id = p.id
  where
    (
      trim(coalesce(p_query, '')) = ''
      or p.full_name ilike '%' || trim(p_query) || '%'
      or p.phone     ilike '%' || trim(p_query) || '%'
    )
    and (
      trim(coalesce(p_role, '')) = ''
      or p.role::text = trim(p_role)
    )
    and (
      trim(coalesce(p_status, '')) = ''
      or p.status::text = trim(p_status)
    );

  select jsonb_agg(row_to_json(t))
    into v_rows
  from (
    select
      p.id,
      p.full_name,
      p.phone,
      p.role,
      p.kyc_tier,
      p.status,
      p.created_at,
      w.balance,
      w.is_frozen,
      w.currency
    from public.profiles p
    left join public.wallets w on w.user_id = p.id
    where
      (
        trim(coalesce(p_query, '')) = ''
        or p.full_name ilike '%' || trim(p_query) || '%'
        or p.phone     ilike '%' || trim(p_query) || '%'
      )
      and (
        trim(coalesce(p_role, '')) = ''
        or p.role::text = trim(p_role)
      )
      and (
        trim(coalesce(p_status, '')) = ''
        or p.status::text = trim(p_status)
      )
    order by p.created_at desc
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

revoke all on function public.support_search_users(text, int, int, text, text)
  from public;

grant execute on function public.support_search_users(text, int, int, text, text)
  to authenticated;
