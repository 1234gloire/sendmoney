-- Backoffice : métriques de pilotage des transferts internationaux.
-- Réservé aux rôles backoffice via _is_backoffice().

create or replace function public.admin_get_remittance_dashboard_stats()
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_today_start timestamptz := date_trunc('day', now());
  v_rows jsonb;
begin
  if not public._is_backoffice() then
    raise exception 'Accès non autorisé';
  end if;

  with base as (
    select *
    from public.remittances
    where status not in ('quoted', 'expired')
  ),
  stats as (
    select
      count(*) filter (where created_at >= v_today_start) as today_count,
      coalesce(sum(total_charged) filter (where created_at >= v_today_start), 0) as today_collected,
      coalesce(sum(fee_amount) filter (where created_at >= v_today_start), 0) as today_fees,

      count(*) filter (where created_at >= now() - interval '7 days') as last_7d_count,
      coalesce(sum(total_charged) filter (where created_at >= now() - interval '7 days'), 0) as last_7d_collected,
      coalesce(sum(fee_amount) filter (where created_at >= now() - interval '7 days'), 0) as last_7d_fees,

      count(*) filter (where created_at >= now() - interval '30 days') as last_30d_count,
      coalesce(sum(total_charged) filter (where created_at >= now() - interval '30 days'), 0) as last_30d_collected,
      coalesce(sum(fee_amount) filter (where created_at >= now() - interval '30 days'), 0) as last_30d_fees,

      count(*) filter (where status = 'completed') as completed_count,
      count(*) filter (where status = 'failed') as failed_count,
      count(*) filter (where status = 'refund_pending') as refund_pending_count,
      count(*) filter (where status = 'refunded') as refunded_count,
      count(*) filter (where status in ('collecting', 'collected', 'disbursing')) as in_progress_count,

      count(*) filter (
        where status = 'collecting'
          and created_at < now() - interval '30 minutes'
      ) as stale_collecting_count,
      count(*) filter (
        where status in ('collected', 'disbursing')
          and coalesce(collected_at, updated_at, created_at) < now() - interval '30 minutes'
      ) as stale_disbursing_count,
      count(*) filter (
        where status = 'refund_pending'
      ) as refund_alert_count
    from base
  ),
  by_status as (
    select coalesce(jsonb_object_agg(status, count), '{}'::jsonb) as value
    from (
      select status, count(*)::int as count
      from base
      group by status
    ) s
  ),
  by_corridor as (
    select coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb) as value
    from (
      select
        c.send_country,
        c.receive_country,
        c.send_currency,
        c.receive_currency,
        count(*)::int as count,
        coalesce(sum(r.total_charged), 0) as collected,
        coalesce(sum(r.fee_amount), 0) as fees
      from base r
      join public.remittance_corridors c on c.id = r.corridor_id
      group by c.send_country, c.receive_country, c.send_currency, c.receive_currency
      order by count(*) desc
    ) t
  )
  select jsonb_build_object(
    'today', jsonb_build_object(
      'count', stats.today_count,
      'collected', stats.today_collected,
      'fees', stats.today_fees
    ),
    'last_7d', jsonb_build_object(
      'count', stats.last_7d_count,
      'collected', stats.last_7d_collected,
      'fees', stats.last_7d_fees
    ),
    'last_30d', jsonb_build_object(
      'count', stats.last_30d_count,
      'collected', stats.last_30d_collected,
      'fees', stats.last_30d_fees
    ),
    'status', jsonb_build_object(
      'completed', stats.completed_count,
      'failed', stats.failed_count,
      'refund_pending', stats.refund_pending_count,
      'refunded', stats.refunded_count,
      'in_progress', stats.in_progress_count,
      'by_status', by_status.value
    ),
    'alerts', jsonb_build_object(
      'stale_collecting', stats.stale_collecting_count,
      'stale_disbursing', stats.stale_disbursing_count,
      'refund_pending', stats.refund_alert_count
    ),
    'corridors', by_corridor.value
  )
  into v_rows
  from stats, by_status, by_corridor;

  return v_rows;
end;
$function$;

revoke all on function public.admin_get_remittance_dashboard_stats() from public;
grant execute on function public.admin_get_remittance_dashboard_stats() to authenticated;
