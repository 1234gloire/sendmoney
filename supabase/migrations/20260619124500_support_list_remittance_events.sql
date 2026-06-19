-- Backoffice : timeline opérationnelle d'un transfert international.
-- Réservé aux rôles backoffice (admin/support).

create or replace function public.support_list_remittance_events(
  p_remittance_id uuid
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

  if p_remittance_id is null then
    raise exception 'Transfert requis';
  end if;

  if not exists (
    select 1
    from public.remittances r
    where r.id = p_remittance_id
  ) then
    raise exception 'Transfert introuvable';
  end if;

  select coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb)
    into v_rows
  from (
    select
      e.id,
      e.remittance_id,
      e.from_status,
      e.to_status,
      e.source,
      e.detail,
      e.created_at
    from public.remittance_events e
    where e.remittance_id = p_remittance_id
    order by e.created_at asc
  ) t;

  return v_rows;
end;
$function$;

revoke all on function public.support_list_remittance_events(uuid) from public;
grant execute on function public.support_list_remittance_events(uuid) to authenticated;
