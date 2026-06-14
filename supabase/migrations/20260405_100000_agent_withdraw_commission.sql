-- Migration: Retrait de commission agent
-- Permet à un agent de transférer sa commission_balance vers son wallet principal

create or replace function agent_withdraw_commission(
  p_agent_user_id uuid,
  p_amount        numeric,
  p_pin_hash      text
) returns jsonb
language plpgsql security definer as $$
declare
  v_agent_id   uuid;
  v_balance    numeric;
  v_wallet_id  uuid;
begin
  -- Vérifier le PIN
  if not exists (
    select 1 from profiles
    where id = p_agent_user_id and pin_hash = p_pin_hash
  ) then
    raise exception 'PIN incorrect';
  end if;

  -- Récupérer la fiche agent
  select id, commission_balance
    into v_agent_id, v_balance
    from agents
   where user_id = p_agent_user_id;

  if not found then
    raise exception 'Fiche agent introuvable';
  end if;

  -- Valider le montant
  if p_amount <= 0 then
    raise exception 'Montant invalide';
  end if;

  if v_balance < p_amount then
    raise exception 'Solde commission insuffisant';
  end if;

  -- Débiter la commission
  update agents
     set commission_balance = commission_balance - p_amount,
         updated_at = now()
   where id = v_agent_id;

  -- Créditer le wallet
  select id into v_wallet_id
    from wallets
   where user_id = p_agent_user_id;

  if not found then
    raise exception 'Wallet introuvable';
  end if;

  update wallets
     set balance = balance + p_amount,
         updated_at = now()
   where id = v_wallet_id;

  -- Enregistrer la transaction
  insert into transactions(
    id, type, status, amount, fees,
    sender_id, receiver_id, description,
    currency, created_at, updated_at
  ) values (
    gen_random_uuid(),
    'commission_withdrawal',
    'completed',
    p_amount,
    0,
    p_agent_user_id,
    p_agent_user_id,
    'Retrait commission agent',
    'XAF',
    now(),
    now()
  );

  return jsonb_build_object('success', true, 'amount', p_amount);
end;
$$;

grant execute on function agent_withdraw_commission(uuid, numeric, text) to authenticated;
