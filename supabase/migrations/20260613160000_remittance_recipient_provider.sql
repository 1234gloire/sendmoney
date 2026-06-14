-- Ajoute le provider du bénéficiaire (ex: MTN_MOMO_COG / AIRTEL_COG) au devis.
-- Sans lui, le décaissement pawaPay (remittance) est rejeté.
-- Changement de signature -> on DROP l'ancienne fonction avant de recréer.

drop function if exists public.create_remittance_quote(uuid, numeric, text, text, text, text, text);

create or replace function public.create_remittance_quote(
  p_sender_id uuid,
  p_send_amount numeric,
  p_recipient_phone text,
  p_recipient_first_name text default null,
  p_recipient_last_name text default null,
  p_recipient_provider text default null,
  p_send_country text default 'SEN',
  p_receive_country text default 'COG'
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_corridor public.remittance_corridors;
  v_amounts jsonb;
  v_reference text;
  v_id uuid;
  v_expires timestamptz;
begin
  if auth.uid() is distinct from p_sender_id then
    raise exception 'Operation non autorisee';
  end if;

  if p_send_amount is null or p_send_amount <= 0 then
    raise exception 'Montant invalide';
  end if;

  if coalesce(trim(p_recipient_phone), '') = '' then
    raise exception 'Numero du beneficiaire manquant';
  end if;

  if coalesce(trim(p_recipient_provider), '') = '' then
    raise exception 'Operateur du beneficiaire manquant';
  end if;

  select * into v_corridor
  from public.remittance_corridors
  where send_country = p_send_country
    and receive_country = p_receive_country
    and is_active = true
  limit 1;

  if not found then
    raise exception 'Aucun corridor actif pour % -> %', p_send_country, p_receive_country;
  end if;

  if p_send_amount < v_corridor.min_amount then
    raise exception 'Montant inferieur au minimum (% %)', v_corridor.min_amount, v_corridor.send_currency;
  end if;

  if v_corridor.max_amount is not null and p_send_amount > v_corridor.max_amount then
    raise exception 'Montant superieur au maximum (% %)', v_corridor.max_amount, v_corridor.send_currency;
  end if;

  v_amounts := public._remittance_quote_amounts(v_corridor, p_send_amount);
  v_reference := public._tx_reference();
  v_expires := now() + make_interval(secs => v_corridor.quote_ttl_seconds);

  insert into public.remittances (
    reference, sender_id, corridor_id, status,
    send_currency, send_amount, fee_amount, total_charged,
    receive_currency, fx_rate, receive_amount,
    recipient_phone, recipient_first_name, recipient_last_name, recipient_provider,
    quote_expires_at
  ) values (
    v_reference, p_sender_id, v_corridor.id, 'quoted',
    v_corridor.send_currency,
    (v_amounts->>'send_amount')::numeric,
    (v_amounts->>'fee_amount')::numeric,
    (v_amounts->>'total_charged')::numeric,
    v_corridor.receive_currency,
    v_corridor.fx_rate,
    (v_amounts->>'receive_amount')::numeric,
    trim(p_recipient_phone), p_recipient_first_name, p_recipient_last_name, trim(p_recipient_provider),
    v_expires
  )
  returning id into v_id;

  insert into public.remittance_events (remittance_id, from_status, to_status, source, detail)
  values (v_id, null, 'quoted', 'client', jsonb_build_object('corridor', v_corridor.id));

  return jsonb_build_object(
    'success', true,
    'remittance_id', v_id,
    'reference', v_reference,
    'status', 'quoted',
    'send_currency', v_corridor.send_currency,
    'send_amount', (v_amounts->>'send_amount')::numeric,
    'fee_amount', (v_amounts->>'fee_amount')::numeric,
    'total_charged', (v_amounts->>'total_charged')::numeric,
    'receive_currency', v_corridor.receive_currency,
    'fx_rate', v_corridor.fx_rate,
    'receive_amount', (v_amounts->>'receive_amount')::numeric,
    'quote_expires_at', v_expires
  );
end;
$$;

revoke all on function public.create_remittance_quote(uuid, numeric, text, text, text, text, text, text) from public;
grant execute on function public.create_remittance_quote(uuid, numeric, text, text, text, text, text, text) to authenticated;
