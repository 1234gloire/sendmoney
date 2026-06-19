-- Backoffice : file opérationnelle des transferts internationaux à traiter.
-- Remonte uniquement les cas qui méritent une revue support/admin.

create or replace function public.support_list_remittance_action_items(
  p_case text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_rows jsonb;
begin
  if not public._is_backoffice() then
    raise exception 'Accès non autorisé';
  end if;

  select coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb)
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
      sp.phone as sender_phone,
      case
        when r.status = 'refund_pending' then 'refund_pending'
        when r.status = 'collecting'
          and r.created_at < now() - interval '30 minutes'
          then 'stale_collecting'
        when r.status in ('collected', 'disbursing')
          and coalesce(r.collected_at, r.updated_at, r.created_at) < now() - interval '30 minutes'
          then 'stale_disbursing'
        when r.status = 'failed'
          and r.created_at >= now() - interval '24 hours'
          then 'failed_recent'
      end as action_reason,
      floor(extract(epoch from (
        now() - case
          when r.status in ('collected', 'disbursing')
            then coalesce(r.collected_at, r.updated_at, r.created_at)
          else r.created_at
        end
      )) / 60)::int as action_age_minutes
    from public.remittances r
    join public.remittance_corridors c on c.id = r.corridor_id
    left join public.profiles sp on sp.id = r.sender_id
    where (
      r.status = 'refund_pending'
      or (
        r.status = 'collecting'
        and r.created_at < now() - interval '30 minutes'
      )
      or (
        r.status in ('collected', 'disbursing')
        and coalesce(r.collected_at, r.updated_at, r.created_at) < now() - interval '30 minutes'
      )
      or (
        r.status = 'failed'
        and r.created_at >= now() - interval '24 hours'
      )
    )
    and (
      p_case is null
      or p_case = ''
      or p_case = case
        when r.status = 'refund_pending' then 'refund_pending'
        when r.status = 'collecting'
          and r.created_at < now() - interval '30 minutes'
          then 'stale_collecting'
        when r.status in ('collected', 'disbursing')
          and coalesce(r.collected_at, r.updated_at, r.created_at) < now() - interval '30 minutes'
          then 'stale_disbursing'
        when r.status = 'failed'
          and r.created_at >= now() - interval '24 hours'
          then 'failed_recent'
      end
    )
    order by
      case
        when r.status = 'refund_pending' then 1
        when r.status in ('collected', 'disbursing') then 2
        when r.status = 'collecting' then 3
        when r.status = 'failed' then 4
        else 9
      end,
      r.created_at asc
    limit 100
  ) t
  where t.action_reason is not null;

  return v_rows;
end;
$function$;

revoke all on function public.support_list_remittance_action_items(text) from public;
grant execute on function public.support_list_remittance_action_items(text) to authenticated;
