-- Backoffice remittance operational cases.
-- Dedicated to international transfers, separate from domestic transaction_disputes.

create table if not exists public.remittance_support_cases (
  id uuid primary key default gen_random_uuid(),
  remittance_id uuid not null references public.remittances (id) on delete cascade,
  opened_by uuid references public.profiles (id) on delete set null,
  assigned_to uuid references public.profiles (id) on delete set null,
  status text not null default 'open',
  priority text not null default 'normal',
  reason text not null,
  description text,
  resolution_note text,
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint chk_remittance_support_case_status
    check (status in ('open', 'investigating', 'resolved')),
  constraint chk_remittance_support_case_priority
    check (priority in ('low', 'normal', 'high', 'critical')),
  constraint uq_remittance_support_case_remittance unique (remittance_id)
);

create index if not exists idx_remittance_support_cases_status
  on public.remittance_support_cases (status, priority, created_at desc);
create index if not exists idx_remittance_support_cases_assigned
  on public.remittance_support_cases (assigned_to, status);

drop trigger if exists trg_remittance_support_cases_updated_at
  on public.remittance_support_cases;
create trigger trg_remittance_support_cases_updated_at
  before update on public.remittance_support_cases
  for each row execute function public._touch_updated_at();

alter table public.remittance_support_cases enable row level security;

drop policy if exists remittance_support_cases_select_backoffice
  on public.remittance_support_cases;
create policy remittance_support_cases_select_backoffice
  on public.remittance_support_cases for select
  using (public._is_backoffice());

drop policy if exists remittance_support_cases_insert_backoffice
  on public.remittance_support_cases;
create policy remittance_support_cases_insert_backoffice
  on public.remittance_support_cases for insert
  with check (public._is_backoffice());

drop policy if exists remittance_support_cases_update_backoffice
  on public.remittance_support_cases;
create policy remittance_support_cases_update_backoffice
  on public.remittance_support_cases for update
  using (public._is_backoffice());

create or replace function public.support_open_remittance_case(
  p_remittance_id uuid,
  p_reason text,
  p_priority text default 'normal',
  p_description text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_rem record;
  v_case record;
  v_reason text := coalesce(nullif(trim(p_reason), ''), 'other');
  v_priority text := coalesce(nullif(trim(p_priority), ''), 'normal');
begin
  if not public._is_backoffice() then
    raise exception 'Accès non autorisé';
  end if;

  if v_priority not in ('low', 'normal', 'high', 'critical') then
    raise exception 'Priorité invalide';
  end if;

  select *
    into v_rem
  from public.remittances
  where id = p_remittance_id
  for update;

  if not found then
    raise exception 'Transfert introuvable';
  end if;

  insert into public.remittance_support_cases (
    remittance_id,
    opened_by,
    status,
    priority,
    reason,
    description
  ) values (
    p_remittance_id,
    auth.uid(),
    'open',
    v_priority,
    v_reason,
    nullif(trim(coalesce(p_description, '')), '')
  )
  on conflict (remittance_id) do update
     set status = case
           when public.remittance_support_cases.status = 'resolved'
             then 'investigating'
           else public.remittance_support_cases.status
         end,
         priority = excluded.priority,
         reason = excluded.reason,
         description = coalesce(excluded.description, public.remittance_support_cases.description),
         resolved_at = null,
         updated_at = now()
  returning * into v_case;

  insert into public.remittance_events (
    remittance_id,
    from_status,
    to_status,
    source,
    detail
  ) values (
    p_remittance_id,
    v_rem.status,
    v_rem.status,
    'backoffice',
    jsonb_build_object(
      'action', 'open_case',
      'case_id', v_case.id,
      'case_status', v_case.status,
      'priority', v_case.priority,
      'reason', v_case.reason,
      'description', v_case.description,
      'actor_id', auth.uid()
    )
  );

  perform public._backoffice_audit(
    'remittance_case_opened',
    'remittance',
    p_remittance_id::text,
    v_rem.sender_id,
    jsonb_build_object(
      'case_id', v_case.id,
      'case_status', v_case.status,
      'priority', v_case.priority,
      'reason', v_case.reason
    )
  );

  return jsonb_build_object(
    'success', true,
    'case_id', v_case.id,
    'case_status', v_case.status,
    'priority', v_case.priority,
    'reason', v_case.reason
  );
end;
$function$;

revoke all on function public.support_open_remittance_case(uuid, text, text, text) from public;
grant execute on function public.support_open_remittance_case(uuid, text, text, text) to authenticated;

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
      sc.id as support_case_id,
      sc.status as support_case_status,
      sc.priority as support_case_priority,
      sc.reason as support_case_reason,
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
    left join public.remittance_support_cases sc on sc.remittance_id = r.id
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
        when sc.status = 'open' then 0
        when sc.status = 'investigating' then 1
        else 2
      end,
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
