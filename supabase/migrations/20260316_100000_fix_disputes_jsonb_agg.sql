-- Fix: operator does not exist: record ->> unknown
-- jsonb_agg(r order by r->>'...') échoue car r est un record, pas du jsonb.
-- La sous-requête a déjà son propre ORDER BY — on retire celui de jsonb_agg.

-- ---------------------------------------------------------------------------
-- my_disputes (client)
-- ---------------------------------------------------------------------------
create or replace function public.my_disputes(
  p_page   integer default 1,
  p_limit  integer default 20
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_offset  integer := (p_page - 1) * p_limit;
  v_total   integer;
  v_rows    jsonb;
begin
  if v_user_id is null then
    raise exception 'Session invalide';
  end if;

  select count(*) into v_total
  from public.transaction_disputes
  where reporter_id = v_user_id;

  select coalesce(jsonb_agg(r), '[]'::jsonb)
  into v_rows
  from (
    select
      d.id,
      d.transaction_id,
      d.type,
      d.description,
      d.status,
      d.resolution_note,
      d.created_at,
      d.updated_at,
      t.reference   as tx_reference,
      t.amount      as tx_amount,
      t.type        as tx_type,
      t.created_at  as tx_date
    from public.transaction_disputes d
    join public.transactions t on t.id = d.transaction_id
    where d.reporter_id = v_user_id
    order by d.created_at desc
    limit p_limit offset v_offset
  ) r;

  return jsonb_build_object(
    'total',  v_total,
    'page',   p_page,
    'limit',  p_limit,
    'items',  v_rows
  );
end;
$$;

revoke all on function public.my_disputes(integer, integer) from public;
grant execute on function public.my_disputes(integer, integer) to authenticated;


-- ---------------------------------------------------------------------------
-- admin_list_disputes (backoffice)
-- ---------------------------------------------------------------------------
create or replace function public.admin_list_disputes(
  p_page    integer default 1,
  p_limit   integer default 30,
  p_status  text    default null,
  p_type    text    default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset integer := (p_page - 1) * p_limit;
  v_total  integer;
  v_rows   jsonb;
begin
  if not public._is_backoffice() then
    raise exception 'Accès refusé';
  end if;

  select count(*)
  into v_total
  from public.transaction_disputes d
  where (p_status is null or d.status = p_status)
    and (p_type   is null or d.type   = p_type);

  select coalesce(jsonb_agg(r), '[]'::jsonb)
  into v_rows
  from (
    select
      d.id,
      d.transaction_id,
      d.type,
      d.status,
      d.description,
      d.resolution_note,
      d.created_at,
      d.updated_at,
      pr.full_name  as reporter_name,
      pr.phone      as reporter_phone,
      pa.full_name  as assigned_name,
      t.reference   as tx_reference,
      t.amount      as tx_amount,
      t.type        as tx_type,
      t.created_at  as tx_date
    from public.transaction_disputes d
    join public.profiles pr on pr.id = d.reporter_id
    join public.transactions t on t.id = d.transaction_id
    left join public.profiles pa on pa.id = d.assigned_to
    where (p_status is null or d.status = p_status)
      and (p_type   is null or d.type   = p_type)
    order by
      case when d.status = 'open' then 0
           when d.status = 'investigating' then 1
           else 2 end,
      d.created_at desc
    limit p_limit offset v_offset
  ) r;

  return jsonb_build_object(
    'total', v_total,
    'page',  p_page,
    'limit', p_limit,
    'items', v_rows
  );
end;
$$;

revoke all on function public.admin_list_disputes(integer, integer, text, text) from public;
grant execute on function public.admin_list_disputes(integer, integer, text, text) to authenticated;
