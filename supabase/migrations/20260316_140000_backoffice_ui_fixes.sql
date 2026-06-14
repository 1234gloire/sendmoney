-- =============================================================================
-- BACKOFFICE UI FIXES
-- =============================================================================
-- Fix 1 : admin_list_disputes — ajouter tx_fees au SELECT
--         (nécessaire pour afficher le montant total remboursé dans le dialog reversal)
-- Fix 2 : admin_list_kyc_documents — cast ::text sur k.status dans WHERE
--         (évite 42883 si kyc_documents.status est un enum)
-- =============================================================================

-- ---------------------------------------------------------------------------
-- Fix 1 : admin_list_disputes — tx_fees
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
  where (p_status is null or d.status::text = p_status)
    and (p_type   is null or d.type::text   = p_type);

  select coalesce(jsonb_agg(r), '[]'::jsonb)
  into v_rows
  from (
    select
      d.id,
      d.transaction_id,
      d.reporter_id,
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
      t.fees        as tx_fees,       -- ajouté
      t.type        as tx_type,
      t.created_at  as tx_date
    from public.transaction_disputes d
    join public.profiles pr on pr.id = d.reporter_id
    join public.transactions t on t.id = d.transaction_id
    left join public.profiles pa on pa.id = d.assigned_to
    where (p_status is null or d.status::text = p_status)
      and (p_type   is null or d.type::text   = p_type)
    order by
      case when d.status::text = 'open'          then 0
           when d.status::text = 'investigating' then 1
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


-- ---------------------------------------------------------------------------
-- Fix 2 : admin_list_kyc_documents — cast ::text sur k.status
-- ---------------------------------------------------------------------------
create or replace function public.admin_list_kyc_documents(
  p_page    int  default 1,
  p_limit   int  default 20,
  p_status  text default null,
  p_user_id uuid default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset int  := (p_page - 1) * p_limit;
  v_total  int;
  v_data   jsonb;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  select count(*)
    into v_total
  from public.kyc_documents k
  where (p_status  is null or k.status::text = p_status)    -- cast ajouté
    and (p_user_id is null or k.user_id      = p_user_id);

  with docs as (
    select
      k.id,
      k.user_id,
      p.full_name                    as user_full_name,
      p.phone                        as user_phone,
      p.kyc_tier::text               as current_kyc_tier,
      k.document_type,
      k.document_number,
      k.file_path,
      k.status::text                 as status,
      k.metadata,
      k.created_at,
      k.reviewed_at,
      rev.full_name                  as reviewed_by_name
    from public.kyc_documents k
    join public.profiles p        on p.id  = k.user_id
    left join public.profiles rev on rev.id = k.reviewed_by
    where (p_status  is null or k.status::text = p_status)
      and (p_user_id is null or k.user_id      = p_user_id)
    order by
      case when k.status::text = 'pending' then 0 else 1 end,
      k.created_at desc
    limit p_limit offset v_offset
  )
  select coalesce(jsonb_agg(row_to_json(docs)), '[]'::jsonb)
    into v_data
  from docs;

  return jsonb_build_object(
    'data',  v_data,
    'total', v_total,
    'page',  p_page,
    'limit', p_limit
  );
end;
$$;

revoke all on function public.admin_list_kyc_documents(int, int, text, uuid) from public;
grant execute on function public.admin_list_kyc_documents(int, int, text, uuid) to authenticated;
