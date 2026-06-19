-- Backoffice remittance notes.
-- Allows support/admin users to record an operational note on a transfer
-- without forcing a financial state transition.

create or replace function public.support_add_remittance_note(
  p_remittance_id uuid,
  p_note text,
  p_action text default 'support_note'
) returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_rem record;
  v_event_id uuid;
  v_action text := coalesce(nullif(trim(p_action), ''), 'support_note');
begin
  if not public._is_backoffice() then
    raise exception 'Accès non autorisé';
  end if;

  if length(trim(coalesce(p_note, ''))) < 3 then
    raise exception 'Note trop courte';
  end if;

  select *
    into v_rem
  from public.remittances
  where id = p_remittance_id
  for update;

  if not found then
    raise exception 'Transfert introuvable';
  end if;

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
      'action', v_action,
      'note', trim(p_note),
      'actor_id', auth.uid()
    )
  )
  returning id into v_event_id;

  update public.remittances
     set updated_at = now()
   where id = p_remittance_id;

  perform public._backoffice_audit(
    'remittance_note_added',
    'remittance',
    p_remittance_id::text,
    v_rem.sender_id,
    jsonb_build_object(
      'event_id', v_event_id,
      'status', v_rem.status,
      'action', v_action
    )
  );

  return jsonb_build_object(
    'success', true,
    'event_id', v_event_id,
    'status', v_rem.status
  );
end;
$function$;

revoke all on function public.support_add_remittance_note(uuid, text, text) from public;
grant execute on function public.support_add_remittance_note(uuid, text, text) to authenticated;
