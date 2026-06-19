-- Backoffice : liste paginée des transferts internationaux (remittances).
-- Réservé aux rôles backoffice (admin/support) via _is_backoffice().
-- Calqué sur support_list_transactions (même format {data,total,page,limit}).

create or replace function public.support_list_remittances(
  p_page      int         default 1,
  p_limit     int         default 20,
  p_status    text        default null,
  p_corridor  text        default null,  -- ex 'SEN-COG'
  p_date_from timestamptz default null,
  p_date_to   timestamptz default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset int := (greatest(p_page, 1) - 1) * least(coalesce(p_limit, 20), 100);
  v_limit  int := least(coalesce(p_limit, 20), 100);
  v_total  int;
  v_rows   jsonb;
begin
  if not public._is_backoffice() then
    raise exception 'Accès non autorisé';
  end if;

  select count(*)
    into v_total
  from public.remittances r
  join public.remittance_corridors c on c.id = r.corridor_id
  where (p_status   is null or r.status = p_status)
    and (p_corridor is null
         or (c.send_country || '-' || c.receive_country) = p_corridor)
    and (p_date_from is null or r.created_at >= p_date_from)
    and (p_date_to   is null or r.created_at <= p_date_to)
    and r.status not in ('quoted', 'expired'); -- on n'affiche pas les devis abandonnés

  select jsonb_agg(row_to_json(t))
    into v_rows
  from (
    select
      r.id,
      r.reference,
      r.status,
      c.send_country,
      c.receive_country,
      r.send_currency,
      r.send_amount,
      r.fee_amount,
      r.total_charged,
      r.receive_currency,
      r.receive_amount,
      r.fx_rate,
      r.recipient_phone,
      r.recipient_first_name,
      r.recipient_last_name,
      r.recipient_provider,
      r.failure_code,
      r.failure_message,
      r.pawapay_deposit_id,
      r.pawapay_remittance_id,
      r.created_at,
      r.completed_at,
      sp.full_name as sender_name,
      sp.phone     as sender_phone
    from public.remittances r
    join public.remittance_corridors c on c.id = r.corridor_id
    left join public.profiles sp on sp.id = r.sender_id
    where (p_status   is null or r.status = p_status)
      and (p_corridor is null
           or (c.send_country || '-' || c.receive_country) = p_corridor)
      and (p_date_from is null or r.created_at >= p_date_from)
      and (p_date_to   is null or r.created_at <= p_date_to)
      and r.status not in ('quoted', 'expired')
    order by r.created_at desc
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

revoke all on function public.support_list_remittances(int, int, text, text, timestamptz, timestamptz) from public;
grant execute on function public.support_list_remittances(int, int, text, text, timestamptz, timestamptz) to authenticated;
