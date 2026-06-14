-- ============================================================================
-- TRANSACTION DISPUTES — RPC Functions
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. report_dispute  (client)
--    Soumet un incident sur une de ses transactions
-- ---------------------------------------------------------------------------
create or replace function public.report_dispute(
  p_transaction_id uuid,
  p_type           text,
  p_description    text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_dispute_id uuid;
begin
  if v_user_id is null then
    raise exception 'Session invalide';
  end if;

  if p_type not in ('wrong_recipient','cash_not_received','merchant_dispute','double_attempt','other') then
    raise exception 'Type de dossier invalide';
  end if;

  if length(trim(p_description)) < 10 then
    raise exception 'La description doit contenir au moins 10 caractères';
  end if;

  -- Vérifier que la transaction appartient à l'utilisateur
  if not exists (
    select 1 from public.transactions
    where id = p_transaction_id
      and (sender_id = v_user_id or receiver_id = v_user_id)
      and status = 'completed'
  ) then
    raise exception 'Transaction introuvable ou non éligible';
  end if;

  -- Vérifier qu'il n'y a pas déjà un dossier ouvert sur cette transaction
  if exists (
    select 1 from public.transaction_disputes
    where transaction_id = p_transaction_id
      and reporter_id = v_user_id
      and status in ('open', 'investigating')
  ) then
    raise exception 'Un dossier est déjà ouvert pour cette transaction';
  end if;

  insert into public.transaction_disputes (
    transaction_id, reporter_id, type, description, status
  ) values (
    p_transaction_id, v_user_id, p_type, trim(p_description), 'open'
  )
  returning id into v_dispute_id;

  insert into public.audit_logs (action, entity_type, entity_id, actor_id, metadata)
  values (
    'dispute_opened', 'transaction_dispute', v_dispute_id::text, v_user_id,
    jsonb_build_object('transaction_id', p_transaction_id, 'type', p_type)
  );

  return jsonb_build_object('success', true, 'dispute_id', v_dispute_id);
end;
$$;

revoke all on function public.report_dispute(uuid, text, text) from public;
grant execute on function public.report_dispute(uuid, text, text) to authenticated;


-- ---------------------------------------------------------------------------
-- 2. my_disputes  (client)
--    Liste les dossiers du client connecté
-- ---------------------------------------------------------------------------
create or replace function public.my_disputes(
  p_page   integer default 1,
  p_limit  integer default 20
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_offset  integer := (p_page - 1) * p_limit;
  v_total   integer;
  v_rows    jsonb;
begin
  if v_user_id is null then
    raise exception 'Session invalide';
  end if;

  select count(*) into v_total
  from public.transaction_disputes
  where reporter_id = v_user_id;

  select coalesce(jsonb_agg(r order by r->>'created_at' desc), '[]'::jsonb)
  into v_rows
  from (
    select
      d.id,
      d.transaction_id,
      d.type,
      d.description,
      d.status,
      d.resolution_note,
      d.created_at,
      d.updated_at,
      t.reference   as tx_reference,
      t.amount      as tx_amount,
      t.type        as tx_type,
      t.created_at  as tx_date
    from public.transaction_disputes d
    join public.transactions t on t.id = d.transaction_id
    where d.reporter_id = v_user_id
    order by d.created_at desc
    limit p_limit offset v_offset
  ) r;

  return jsonb_build_object(
    'total',  v_total,
    'page',   p_page,
    'limit',  p_limit,
    'items',  v_rows
  );
end;
$$;

revoke all on function public.my_disputes(integer, integer) from public;
grant execute on function public.my_disputes(integer, integer) to authenticated;


-- ---------------------------------------------------------------------------
-- 3. admin_list_disputes  (backoffice)
-- ---------------------------------------------------------------------------
create or replace function public.admin_list_disputes(
  p_page    integer default 1,
  p_limit   integer default 30,
  p_status  text    default null,
  p_type    text    default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset integer := (p_page - 1) * p_limit;
  v_total  integer;
  v_rows   jsonb;
begin
  if not public._is_backoffice() then
    raise exception 'Accès refusé';
  end if;

  select count(*)
  into v_total
  from public.transaction_disputes d
  where (p_status is null or d.status = p_status)
    and (p_type   is null or d.type   = p_type);

  select coalesce(jsonb_agg(r order by r->>'created_at' desc), '[]'::jsonb)
  into v_rows
  from (
    select
      d.id,
      d.transaction_id,
      d.type,
      d.status,
      d.description,
      d.resolution_note,
      d.created_at,
      d.updated_at,
      -- reporter
      pr.full_name  as reporter_name,
      pr.phone      as reporter_phone,
      -- assigned
      pa.full_name  as assigned_name,
      -- transaction
      t.reference   as tx_reference,
      t.amount      as tx_amount,
      t.type        as tx_type,
      t.created_at  as tx_date
    from public.transaction_disputes d
    join public.profiles pr on pr.id = d.reporter_id
    join public.transactions t on t.id = d.transaction_id
    left join public.profiles pa on pa.id = d.assigned_to
    where (p_status is null or d.status = p_status)
      and (p_type   is null or d.type   = p_type)
    order by
      case when d.status = 'open' then 0
           when d.status = 'investigating' then 1
           else 2 end,
      d.created_at desc
    limit p_limit offset v_offset
  ) r;

  return jsonb_build_object(
    'total', v_total,
    'page',  p_page,
    'limit', p_limit,
    'items', v_rows
  );
end;
$$;

revoke all on function public.admin_list_disputes(integer, integer, text, text) from public;
grant execute on function public.admin_list_disputes(integer, integer, text, text) to authenticated;


-- ---------------------------------------------------------------------------
-- 4. admin_get_dispute  (backoffice)
--    Détail complet d'un dossier : infos + notes
-- ---------------------------------------------------------------------------
create or replace function public.admin_get_dispute(
  p_dispute_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_dispute jsonb;
  v_notes   jsonb;
begin
  if not public._is_backoffice() then
    raise exception 'Accès refusé';
  end if;

  select to_jsonb(r) into v_dispute
  from (
    select
      d.id,
      d.transaction_id,
      d.type,
      d.status,
      d.description,
      d.resolution_note,
      d.assigned_to,
      d.created_at,
      d.updated_at,
      pr.full_name  as reporter_name,
      pr.phone      as reporter_phone,
      pr.id         as reporter_id,
      pa.full_name  as assigned_name,
      t.reference   as tx_reference,
      t.amount      as tx_amount,
      t.fees        as tx_fees,
      t.type        as tx_type,
      t.status      as tx_status,
      t.created_at  as tx_date,
      -- receiver name for context
      prr.full_name as tx_receiver_name,
      -- reversal if any
      rv.id              as reversal_id,
      rv.created_at      as reversal_date,
      rv.reason          as reversal_reason,
      pe.full_name       as reversal_executed_by
    from public.transaction_disputes d
    join public.profiles pr on pr.id = d.reporter_id
    join public.transactions t on t.id = d.transaction_id
    left join public.profiles pa  on pa.id  = d.assigned_to
    left join public.profiles prr on prr.id = t.receiver_id
    left join public.transaction_reversals rv on rv.dispute_id = d.id
    left join public.profiles pe on pe.id = rv.executed_by
    where d.id = p_dispute_id
  ) r;

  if v_dispute is null then
    raise exception 'Dossier introuvable';
  end if;

  select coalesce(jsonb_agg(n order by n->>'created_at' asc), '[]'::jsonb)
  into v_notes
  from (
    select
      dn.id,
      dn.content,
      dn.is_internal,
      dn.created_at,
      pa.full_name as author_name
    from public.dispute_notes dn
    join public.profiles pa on pa.id = dn.author_id
    where dn.dispute_id = p_dispute_id
  ) n;

  return jsonb_build_object('dispute', v_dispute, 'notes', v_notes);
end;
$$;

revoke all on function public.admin_get_dispute(uuid) from public;
grant execute on function public.admin_get_dispute(uuid) to authenticated;


-- ---------------------------------------------------------------------------
-- 5. admin_update_dispute_status  (backoffice)
-- ---------------------------------------------------------------------------
create or replace function public.admin_update_dispute_status(
  p_dispute_id  uuid,
  p_new_status  text,
  p_note        text default null,
  p_assigned_to uuid default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor_id uuid := auth.uid();
  v_current  text;
begin
  if not public._is_backoffice() then
    raise exception 'Accès refusé';
  end if;

  if p_new_status not in ('open','investigating','resolved','rejected') then
    raise exception 'Statut invalide (utilisez admin_reverse_transaction pour un reversal)';
  end if;

  select status into v_current
  from public.transaction_disputes
  where id = p_dispute_id;

  if not found then
    raise exception 'Dossier introuvable';
  end if;

  if v_current in ('resolved','rejected','reversed') then
    raise exception 'Ce dossier est déjà clôturé';
  end if;

  update public.transaction_disputes
  set
    status          = p_new_status,
    assigned_to     = coalesce(p_assigned_to, assigned_to),
    resolution_note = coalesce(p_note, resolution_note),
    updated_at      = now()
  where id = p_dispute_id;

  -- Note automatique de changement de statut
  if p_note is not null and length(trim(p_note)) > 0 then
    insert into public.dispute_notes (dispute_id, author_id, content, is_internal)
    values (p_dispute_id, v_actor_id, trim(p_note), true);
  end if;

  insert into public.audit_logs (action, entity_type, entity_id, actor_id, metadata)
  values (
    'dispute_status_updated', 'transaction_dispute', p_dispute_id::text, v_actor_id,
    jsonb_build_object('old_status', v_current, 'new_status', p_new_status)
  );

  return jsonb_build_object('success', true, 'new_status', p_new_status);
end;
$$;

revoke all on function public.admin_update_dispute_status(uuid, text, text, uuid) from public;
grant execute on function public.admin_update_dispute_status(uuid, text, text, uuid) to authenticated;


-- ---------------------------------------------------------------------------
-- 6. admin_add_dispute_note  (backoffice)
-- ---------------------------------------------------------------------------
create or replace function public.admin_add_dispute_note(
  p_dispute_id  uuid,
  p_content     text,
  p_is_internal boolean default true
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor_id uuid := auth.uid();
  v_note_id  uuid;
begin
  if not public._is_backoffice() then
    raise exception 'Accès refusé';
  end if;

  if length(trim(p_content)) < 2 then
    raise exception 'Contenu de la note trop court';
  end if;

  if not exists (select 1 from public.transaction_disputes where id = p_dispute_id) then
    raise exception 'Dossier introuvable';
  end if;

  insert into public.dispute_notes (dispute_id, author_id, content, is_internal)
  values (p_dispute_id, v_actor_id, trim(p_content), p_is_internal)
  returning id into v_note_id;

  return jsonb_build_object('success', true, 'note_id', v_note_id);
end;
$$;

revoke all on function public.admin_add_dispute_note(uuid, text, boolean) from public;
grant execute on function public.admin_add_dispute_note(uuid, text, boolean) to authenticated;


-- ---------------------------------------------------------------------------
-- 7. admin_reverse_transaction  (admin uniquement)
--    Reversal atomique : débit destinataire → crédit expéditeur
--    Eligibles : transfer | payment (pas cashin/cashout)
-- ---------------------------------------------------------------------------
create or replace function public.admin_reverse_transaction(
  p_dispute_id uuid,
  p_reason     text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor_id       uuid := auth.uid();
  v_dispute        record;
  v_tx             record;
  v_reversal_ref   text;
  v_reversal_tx_id uuid := gen_random_uuid();
  v_debited_wallet record;
  v_credited_wallet record;
  v_available_balance numeric;
begin
  -- Admin uniquement
  if not public._is_admin() then
    raise exception 'Réservé aux administrateurs';
  end if;

  if length(trim(p_reason)) < 5 then
    raise exception 'Motif du reversal obligatoire (min 5 caractères)';
  end if;

  -- Charger le dossier (lock for update)
  select * into v_dispute
  from public.transaction_disputes
  where id = p_dispute_id
  for update;

  if not found then
    raise exception 'Dossier introuvable';
  end if;

  if v_dispute.status not in ('open', 'investigating') then
    raise exception 'Ce dossier est déjà clôturé (statut: %)', v_dispute.status;
  end if;

  -- Charger la transaction originale
  select * into v_tx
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

  -- Vérifier qu'un reversal n'existe pas déjà
  if exists (
    select 1 from public.transaction_reversals where dispute_id = p_dispute_id
  ) then
    raise exception 'Un reversal a déjà été exécuté pour ce dossier';
  end if;

  -- Identifier les wallets
  -- Pour transfer : sender → créditer, receiver → débiter
  -- Pour payment  : sender (client) → créditer, receiver (merchant) → débiter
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

  -- Verrouillage ordonné anti-deadlock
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

  -- Générer référence reversal
  v_reversal_ref := 'REV-' || upper(substring(gen_random_uuid()::text, 1, 8));

  -- Créer la transaction de reversal
  insert into public.transactions (
    id,
    reference, sender_id, receiver_id, amount, fees,
    currency, type, status, description, metadata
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
    )
  )
  returning id into v_reversal_tx_id;

  -- Débiter le destinataire original
  update public.wallets
  set balance    = balance - v_tx.amount,
      updated_at = now()
  where id = v_debited_wallet.id;

  -- Créditer l'expéditeur original
  update public.wallets
  set balance    = balance + v_tx.amount,
      updated_at = now()
  where id = v_credited_wallet.id;

  -- Enregistrer le reversal
  insert into public.transaction_reversals (
    dispute_id, original_transaction_id, reversal_transaction_id,
    executed_by, reason
  ) values (
    p_dispute_id, v_tx.id, v_reversal_tx_id,
    v_actor_id, trim(p_reason)
  );

  -- Clôturer le dossier
  update public.transaction_disputes
  set status      = 'reversed',
      resolution_note = trim(p_reason),
      updated_at  = now()
  where id = p_dispute_id;

  -- Note interne automatique
  insert into public.dispute_notes (dispute_id, author_id, content, is_internal)
  values (
    p_dispute_id, v_actor_id,
    'Reversal exécuté — ' || trim(p_reason) || ' (réf: ' || v_reversal_ref || ')',
    true
  );

  -- Audit log
  insert into public.audit_logs (action, entity_type, entity_id, actor_id, metadata)
  values (
    'transaction_reversed', 'transaction_dispute', p_dispute_id::text, v_actor_id,
    jsonb_build_object(
      'original_tx_id',  v_tx.id,
      'reversal_tx_id',  v_reversal_tx_id,
      'reversal_ref',    v_reversal_ref,
      'amount',          v_tx.amount,
      'reason',          trim(p_reason)
    )
  );

  return jsonb_build_object(
    'success',              true,
    'reversal_reference',   v_reversal_ref,
    'reversal_tx_id',       v_reversal_tx_id,
    'amount_reversed',      v_tx.amount
  );
end;
$$;

revoke all on function public.admin_reverse_transaction(uuid, text) from public;
grant execute on function public.admin_reverse_transaction(uuid, text) to authenticated;
