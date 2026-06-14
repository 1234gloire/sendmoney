-- Remittance operations — RPC atomiques appelées par les Edge Functions.
-- Sépare la logique "money movement" (validée atomiquement en base) de l'appel
-- réseau pawaPay (fait par l'Edge Function en service_role).

-- ─── start_remittance_collection ───────────────────────────────────────────────
-- Verrouille le devis, valide (propriétaire + PIN + non expiré + état 'quoted'),
-- enregistre l'ID deposit pawaPay + le provider, puis transitionne quoted->collecting.
-- Retourne tout ce dont l'Edge Function a besoin pour appeler POST /v2/deposits.
-- Idempotent : si déjà en 'collecting' avec le même deposit_id, renvoie le payload.

create or replace function public.start_remittance_collection(
  p_sender_id uuid,
  p_remittance_id uuid,
  p_pin_hash text,
  p_deposit_id text,
  p_payer_phone text,
  p_payer_provider text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rem record;
  v_sender record;
begin
  if auth.uid() is distinct from p_sender_id then
    raise exception 'Operation non autorisee';
  end if;

  if coalesce(trim(p_deposit_id), '') = '' then
    raise exception 'Identifiant de collecte manquant';
  end if;

  if coalesce(trim(p_payer_phone), '') = '' then
    raise exception 'Numero de l''expediteur manquant';
  end if;

  if coalesce(trim(p_payer_provider), '') = '' then
    raise exception 'Operateur de l''expediteur manquant';
  end if;

  select * into v_rem
  from public.remittances
  where id = p_remittance_id
  for update;

  if not found then
    raise exception 'Transfert introuvable';
  end if;

  if v_rem.sender_id is distinct from p_sender_id then
    raise exception 'Operation non autorisee';
  end if;

  -- Idempotence : collecte déjà démarrée pour ce même deposit
  if v_rem.status = 'collecting' then
    if v_rem.pawapay_deposit_id is distinct from trim(p_deposit_id) then
      raise exception 'Une collecte est deja en cours pour ce transfert';
    end if;
    return jsonb_build_object(
      'success', true, 'idempotent', true,
      'remittance_id', v_rem.id, 'reference', v_rem.reference,
      'deposit_id', v_rem.pawapay_deposit_id,
      'send_currency', v_rem.send_currency,
      'total_charged', v_rem.total_charged
    );
  end if;

  if v_rem.status <> 'quoted' then
    raise exception 'Ce transfert n''est plus au stade devis';
  end if;

  if v_rem.quote_expires_at <= now() then
    perform public._remittance_apply_transition(
      p_remittance_id, 'expired', 'system',
      jsonb_build_object('reason', 'quote_expired')
    );
    raise exception 'Le devis a expire, merci d''en demander un nouveau';
  end if;

  -- Validation PIN (cohérent avec les autres RPC de mouvement)
  select id, pin_hash, status into v_sender
  from public.profiles
  where id = p_sender_id;

  if not found then
    raise exception 'Expediteur introuvable';
  end if;

  if coalesce(v_sender.status::text, 'active') <> 'active' then
    raise exception 'Compte expediteur inactif';
  end if;

  if coalesce(v_sender.pin_hash, '') = '' or v_sender.pin_hash <> p_pin_hash then
    raise exception 'PIN incorrect';
  end if;

  -- Transition + enregistrement des infos de collecte
  update public.remittances
     set status = 'collecting',
         pawapay_deposit_id = trim(p_deposit_id),
         metadata = metadata || jsonb_build_object(
           'payer_phone', trim(p_payer_phone),
           'payer_provider', trim(p_payer_provider)
         ),
         updated_at = now()
   where id = p_remittance_id;

  insert into public.remittance_events (remittance_id, from_status, to_status, source, detail)
  values (
    p_remittance_id, 'quoted', 'collecting', 'edge',
    jsonb_build_object('deposit_id', trim(p_deposit_id), 'provider', trim(p_payer_provider))
  );

  return jsonb_build_object(
    'success', true,
    'remittance_id', v_rem.id,
    'reference', v_rem.reference,
    'deposit_id', trim(p_deposit_id),
    'send_currency', v_rem.send_currency,
    'send_amount', v_rem.send_amount,
    'fee_amount', v_rem.fee_amount,
    'total_charged', v_rem.total_charged,
    'receive_currency', v_rem.receive_currency,
    'receive_amount', v_rem.receive_amount,
    'recipient_phone', v_rem.recipient_phone
  );
end;
$$;

-- ─── lookup_remittance_by_deposit / by_remittance_id ────────────────────────────
-- Utilisé par le webhook (service_role) pour corréler un callback pawaPay à notre
-- transfert. Renvoie les infos nécessaires pour décider de la suite.

create or replace function public.get_remittance_for_pawapay(
  p_deposit_id text default null,
  p_remittance_id text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rem record;
begin
  if coalesce(trim(p_deposit_id), '') = '' and coalesce(trim(p_remittance_id), '') = '' then
    raise exception 'Aucun identifiant fourni';
  end if;

  select * into v_rem
  from public.remittances
  where (p_deposit_id is not null and pawapay_deposit_id = trim(p_deposit_id))
     or (p_remittance_id is not null and pawapay_remittance_id = trim(p_remittance_id))
  limit 1;

  if not found then
    return jsonb_build_object('success', false, 'error', 'not_found');
  end if;

  return jsonb_build_object(
    'success', true,
    'id', v_rem.id,
    'reference', v_rem.reference,
    'status', v_rem.status,
    'receive_currency', v_rem.receive_currency,
    'receive_amount', v_rem.receive_amount,
    'recipient_phone', v_rem.recipient_phone,
    'recipient_first_name', v_rem.recipient_first_name,
    'recipient_last_name', v_rem.recipient_last_name,
    'recipient_provider', v_rem.recipient_provider,
    'send_amount', v_rem.send_amount,
    'send_currency', v_rem.send_currency,
    'total_charged', v_rem.total_charged,
    'fx_rate', v_rem.fx_rate,
    'pawapay_deposit_id', v_rem.pawapay_deposit_id,
    'pawapay_remittance_id', v_rem.pawapay_remittance_id,
    'sender_id', v_rem.sender_id
  );
end;
$$;

-- ─── set_remittance_disbursement ───────────────────────────────────────────────
-- Le webhook, après collecte confirmée, génère un remittance_id pawaPay et
-- transitionne collected->disbursing AVANT l'appel réseau (pour idempotence).

create or replace function public.set_remittance_disbursement(
  p_remittance_id uuid,
  p_pawapay_remittance_id text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rem record;
begin
  select * into v_rem
  from public.remittances
  where id = p_remittance_id
  for update;

  if not found then
    raise exception 'Transfert introuvable';
  end if;

  if v_rem.status = 'disbursing' then
    return jsonb_build_object('success', true, 'idempotent', true,
      'pawapay_remittance_id', v_rem.pawapay_remittance_id);
  end if;

  if v_rem.status <> 'collected' then
    raise exception 'Transfert pas au stade collecte (etat=%)', v_rem.status;
  end if;

  update public.remittances
     set status = 'disbursing',
         pawapay_remittance_id = trim(p_pawapay_remittance_id),
         disbursed_at = now(),
         updated_at = now()
   where id = p_remittance_id;

  insert into public.remittance_events (remittance_id, from_status, to_status, source, detail)
  values (p_remittance_id, 'collected', 'disbursing', 'webhook',
    jsonb_build_object('pawapay_remittance_id', trim(p_pawapay_remittance_id)));

  return jsonb_build_object('success', true, 'pawapay_remittance_id', trim(p_pawapay_remittance_id));
end;
$$;

-- ─── set_remittance_refund_id ──────────────────────────────────────────────────
-- Le webhook, quand un décaissement échoue (refund_pending), génère un refund_id
-- pawaPay et le stocke AVANT l'appel réseau (idempotence du remboursement).
-- Reste en 'refund_pending' ; le callback refund fera refund_pending->refunded.

create or replace function public.set_remittance_refund_id(
  p_remittance_id uuid,
  p_refund_id text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rem record;
  v_existing text;
begin
  select * into v_rem
  from public.remittances
  where id = p_remittance_id
  for update;

  if not found then
    raise exception 'Transfert introuvable';
  end if;

  if v_rem.status <> 'refund_pending' then
    raise exception 'Transfert pas au stade remboursement (etat=%)', v_rem.status;
  end if;

  v_existing := v_rem.metadata->>'refund_id';

  -- Idempotence : un refund_id existe déjà -> on le renvoie, pas de double refund
  if v_existing is not null and coalesce(trim(v_existing), '') <> '' then
    return jsonb_build_object('success', true, 'idempotent', true, 'refund_id', v_existing);
  end if;

  update public.remittances
     set metadata = metadata || jsonb_build_object('refund_id', trim(p_refund_id)),
         updated_at = now()
   where id = p_remittance_id;

  insert into public.remittance_events (remittance_id, from_status, to_status, source, detail)
  values (p_remittance_id, 'refund_pending', 'refund_pending', 'webhook',
    jsonb_build_object('refund_id', trim(p_refund_id), 'note', 'refund initiated'));

  return jsonb_build_object('success', true, 'refund_id', trim(p_refund_id));
end;
$$;

-- ─── get_remittance_by_refund_id ───────────────────────────────────────────────
-- Corrèle un callback refund pawaPay à notre transfert (le refund_id est stocké
-- dans metadata, pas dans une colonne dédiée).

create or replace function public.get_remittance_by_refund_id(
  p_refund_id text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rem record;
begin
  if coalesce(trim(p_refund_id), '') = '' then
    raise exception 'Identifiant de remboursement manquant';
  end if;

  select * into v_rem
  from public.remittances
  where metadata->>'refund_id' = trim(p_refund_id)
  limit 1;

  if not found then
    return jsonb_build_object('success', false, 'error', 'not_found');
  end if;

  return jsonb_build_object('success', true, 'id', v_rem.id, 'status', v_rem.status,
    'reference', v_rem.reference);
end;
$$;

-- ─── Permissions ───────────────────────────────────────────────────────────────

revoke all on function public.start_remittance_collection(uuid, uuid, text, text, text, text) from public;
grant execute on function public.start_remittance_collection(uuid, uuid, text, text, text, text) to authenticated;

-- Réservés au service_role (webhook). Pas d'accès client.
revoke all on function public.get_remittance_for_pawapay(text, text) from public;
revoke all on function public.set_remittance_disbursement(uuid, text) from public;
revoke all on function public.set_remittance_refund_id(uuid, text) from public;
revoke all on function public.get_remittance_by_refund_id(text) from public;
