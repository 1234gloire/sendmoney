do $$
begin
  alter type public.transaction_type add value if not exists 'reversal';
exception
  when undefined_object then
    null;
end $$;

create or replace function public.admin_reverse_transaction(
  p_dispute_id uuid,
  p_reason     text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor_id          uuid := auth.uid();
  v_dispute           record;
  v_tx                record;
  v_reversal_ref      text;
  v_reversal_tx_id    uuid := gen_random_uuid();
  v_debited_wallet    record;
  v_credited_wallet   record;
  v_available_balance numeric;
begin
  if not public._is_admin() then
    raise exception 'Réservé aux administrateurs';
  end if;

  if length(trim(p_reason)) < 5 then
    raise exception 'Motif du reversal obligatoire (min 5 caractères)';
  end if;

  select *
    into v_dispute
  from public.transaction_disputes
  where id = p_dispute_id
  for update;

  if not found then
    raise exception 'Dossier introuvable';
  end if;

  if v_dispute.status not in ('open', 'investigating') then
    raise exception 'Ce dossier est déjà clôturé (statut: %)', v_dispute.status;
  end if;

  select *
    into v_tx
  from public.transactions
  where id = v_dispute.transaction_id
  for update;

  if not found then
    raise exception 'Transaction originale introuvable';
  end if;

  if v_tx.type not in ('transfer', 'payment') then
    raise exception 'Ce type de transaction (%) ne peut pas être reversé', v_tx.type;
  end if;

  if v_tx.status <> 'completed' then
    raise exception 'Seules les transactions complétées peuvent être reversées';
  end if;

  if exists (
    select 1
    from public.transaction_reversals
    where dispute_id = p_dispute_id
  ) then
    raise exception 'Un reversal a déjà été exécuté pour ce dossier';
  end if;

  select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_debited_wallet
  from public.wallets
  where user_id = v_tx.receiver_id;

  if not found then
    raise exception 'Wallet destinataire introuvable';
  end if;

  select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_credited_wallet
  from public.wallets
  where user_id = v_tx.sender_id;

  if not found then
    raise exception 'Wallet expéditeur introuvable';
  end if;

  if v_debited_wallet.id::text <= v_credited_wallet.id::text then
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_debited_wallet
    from public.wallets
    where id = v_debited_wallet.id
    for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_credited_wallet
    from public.wallets
    where id = v_credited_wallet.id
    for update;
  else
    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_credited_wallet
    from public.wallets
    where id = v_credited_wallet.id
    for update;

    select id, user_id, balance, coalesce(locked_balance, 0) as locked_balance
      into v_debited_wallet
    from public.wallets
    where id = v_debited_wallet.id
    for update;
  end if;

  v_available_balance :=
      coalesce(v_debited_wallet.balance, 0) -
      coalesce(v_debited_wallet.locked_balance, 0);

  if v_available_balance < v_tx.amount then
    raise exception 'Solde insuffisant chez le destinataire pour effectuer le reversal (solde: % XAF, montant: % XAF)',
      v_available_balance, v_tx.amount;
  end if;

  v_reversal_ref := 'REV-' || upper(substring(gen_random_uuid()::text, 1, 8));

  insert into public.transactions (
    id,
    reference,
    sender_id,
    receiver_id,
    amount,
    fees,
    currency,
    type,
    status,
    description,
    metadata,
    created_at
  ) values (
    v_reversal_tx_id,
    v_reversal_ref,
    v_tx.receiver_id,
    v_tx.sender_id,
    v_tx.amount,
    0,
    v_tx.currency,
    'reversal',
    'completed',
    'Reversal dossier #' || left(p_dispute_id::text, 8),
    jsonb_build_object(
      'original_transaction_id', v_tx.id,
      'dispute_id', p_dispute_id,
      'reason', trim(p_reason)
    ),
    now()
  );

  update public.wallets
     set balance = balance - v_tx.amount,
         updated_at = now()
   where id = v_debited_wallet.id;

  update public.wallets
     set balance = balance + v_tx.amount,
         updated_at = now()
   where id = v_credited_wallet.id;

  insert into public.transaction_reversals (
    dispute_id,
    original_transaction_id,
    reversal_transaction_id,
    executed_by,
    reason
  ) values (
    p_dispute_id,
    v_tx.id,
    v_reversal_tx_id,
    v_actor_id,
    trim(p_reason)
  );

  update public.transaction_disputes
     set status = 'reversed',
         resolution_note = trim(p_reason),
         updated_at = now()
   where id = p_dispute_id;

  insert into public.dispute_notes (
    dispute_id,
    author_id,
    content,
    is_internal
  ) values (
    p_dispute_id,
    v_actor_id,
    'Reversal exécuté — ' || trim(p_reason) || ' (réf: ' || v_reversal_ref || ')',
    true
  );

  insert into public.audit_logs (
    action,
    entity_type,
    entity_id,
    actor_id,
    metadata
  ) values (
    'transaction_reversed',
    'transaction_dispute',
    p_dispute_id::text,
    v_actor_id,
    jsonb_build_object(
      'original_tx_id', v_tx.id,
      'reversal_tx_id', v_reversal_tx_id,
      'reversal_ref', v_reversal_ref,
      'amount', v_tx.amount,
      'reason', trim(p_reason)
    )
  );

  return jsonb_build_object(
    'success', true,
    'reversal_reference', v_reversal_ref,
    'reversal_tx_id', v_reversal_tx_id,
    'amount_reversed', v_tx.amount
  );
end;
$$;

revoke all on function public.admin_reverse_transaction(uuid, text) from public;
grant execute on function public.admin_reverse_transaction(uuid, text) to authenticated;
