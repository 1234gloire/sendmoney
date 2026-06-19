-- Backoffice remittance — deux compléments opérationnels :
--   1) support_update_remittance_case : faire avancer un dossier
--      (open -> investigating -> resolved) sans toucher au statut financier.
--   2) support_get_user_details étendu : renvoie aussi les remittances de
--      l'utilisateur, pas seulement ses transactions domestiques.

-- ---------------------------------------------------------------------------
-- 1) Cycle de vie d'un dossier de support remittance
-- ---------------------------------------------------------------------------
create or replace function public.support_update_remittance_case(
  p_case_id uuid,
  p_status text,
  p_resolution_note text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_case record;
  v_rem  record;
  v_status text := nullif(trim(coalesce(p_status, '')), '');
  v_note   text := nullif(trim(coalesce(p_resolution_note, '')), '');
begin
  if not public._is_backoffice() then
    raise exception 'Accès non autorisé';
  end if;

  if v_status is null or v_status not in ('open', 'investigating', 'resolved') then
    raise exception 'Statut de dossier invalide';
  end if;

  if v_status = 'resolved' and v_note is null then
    raise exception 'Une note de résolution est requise pour clôturer un dossier';
  end if;

  select *
    into v_case
  from public.remittance_support_cases
  where id = p_case_id
  for update;

  if not found then
    raise exception 'Dossier introuvable';
  end if;

  select *
    into v_rem
  from public.remittances
  where id = v_case.remittance_id;

  update public.remittance_support_cases
     set status = v_status,
         resolution_note = case
           when v_status = 'resolved' then v_note
           else resolution_note
         end,
         resolved_at = case
           when v_status = 'resolved' then now()
           else null
         end,
         updated_at = now()
   where id = p_case_id
  returning * into v_case;

  insert into public.remittance_events (
    remittance_id,
    from_status,
    to_status,
    source,
    detail
  ) values (
    v_case.remittance_id,
    v_rem.status,
    v_rem.status,
    'backoffice',
    jsonb_build_object(
      'action', 'update_case',
      'case_id', v_case.id,
      'case_status', v_case.status,
      'resolution_note', v_note,
      'actor_id', auth.uid()
    )
  );

  perform public._backoffice_audit(
    'remittance_case_updated',
    'remittance',
    v_case.remittance_id::text,
    v_rem.sender_id,
    jsonb_build_object(
      'case_id', v_case.id,
      'case_status', v_case.status
    )
  );

  return jsonb_build_object(
    'success', true,
    'case_id', v_case.id,
    'case_status', v_case.status,
    'resolved_at', v_case.resolved_at
  );
end;
$function$;

revoke all on function public.support_update_remittance_case(uuid, text, text) from public;
grant execute on function public.support_update_remittance_case(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 2) support_get_user_details : profil + wallet + tx domestiques + remittances
--    (recréation complète pour ajouter le bloc 'remittances')
-- ---------------------------------------------------------------------------
create or replace function public.support_get_user_details(
  p_user_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_profile     jsonb;
  v_wallet      jsonb;
  v_txs         jsonb;
  v_agent       jsonb;
  v_merchant    jsonb;
  v_remittances jsonb;
begin
  if not public._is_backoffice() then
    raise exception 'Accès non autorisé';
  end if;

  select row_to_json(p)
    into v_profile
  from public.profiles p
  where p.id = p_user_id;

  if v_profile is null then
    raise exception 'Utilisateur introuvable';
  end if;

  select row_to_json(w)
    into v_wallet
  from public.wallets w
  where w.user_id = p_user_id;

  select jsonb_agg(row_to_json(t))
    into v_txs
  from (
    select
      tx.id,
      tx.reference,
      tx.type,
      tx.status,
      tx.amount,
      tx.fees,
      tx.currency,
      tx.description,
      tx.created_at,
      sp.full_name as sender_name,
      sp.phone     as sender_phone,
      rp.full_name as receiver_name,
      rp.phone     as receiver_phone
    from public.transactions tx
    left join public.profiles sp on sp.id = tx.sender_id
    left join public.profiles rp on rp.id = tx.receiver_id
    where tx.sender_id = p_user_id or tx.receiver_id = p_user_id
    order by tx.created_at desc
    limit 20
  ) t;

  -- Remittances envoyées par l'utilisateur (transferts internationaux)
  select jsonb_agg(row_to_json(rt))
    into v_remittances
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
      r.created_at,
      r.completed_at
    from public.remittances r
    join public.remittance_corridors c on c.id = r.corridor_id
    where r.sender_id = p_user_id
      and r.status not in ('quoted', 'expired')
    order by r.created_at desc
    limit 20
  ) rt;

  -- Info agent si rôle agent
  select row_to_json(a)
    into v_agent
  from public.agents a
  where a.user_id = p_user_id;

  -- Info marchand si rôle merchant
  select row_to_json(m)
    into v_merchant
  from public.merchants m
  where m.user_id = p_user_id;

  return jsonb_build_object(
    'profile',      v_profile,
    'wallet',       v_wallet,
    'transactions', coalesce(v_txs, '[]'::jsonb),
    'remittances',  coalesce(v_remittances, '[]'::jsonb),
    'agent',        v_agent,
    'merchant',     v_merchant
  );
end;
$$;

revoke all on function public.support_get_user_details(uuid) from public;
grant execute on function public.support_get_user_details(uuid) to authenticated;
