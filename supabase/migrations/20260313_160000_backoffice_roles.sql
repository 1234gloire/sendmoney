/*
  BACKOFFICE ROLES: support + admin
  support : lecture de tout + geler/dégeler wallet
  admin   : tout ce que support peut faire + gerer users/agents/marchands + ajustements
*/

-- ---------------------------------------------------------------------------
-- 0. S'assurer que is_frozen existe sur wallets (colonne utilisée dans l'app)
-- ---------------------------------------------------------------------------
alter table if exists public.wallets
  add column if not exists is_frozen boolean not null default false;

-- ---------------------------------------------------------------------------
-- 1. FONCTIONS HELPER (security definer → bypass RLS pour éviter récursion)
-- ---------------------------------------------------------------------------

-- Retourne le rôle de l'utilisateur courant (sans déclencher les policies)
create or replace function public._current_user_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role
  from public.profiles
  where id = auth.uid()
  limit 1;
$$;

-- Vrai si support OU admin
create or replace function public._is_backoffice()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public._current_user_role(), '') in ('support', 'admin');
$$;

-- Vrai si admin uniquement
create or replace function public._is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public._current_user_role(), '') = 'admin';
$$;

-- Helper : écrit dans audit_logs
create or replace function public._backoffice_audit(
  p_action       text,
  p_entity_type  text,
  p_entity_id    text,
  p_target_id    uuid  default null,
  p_metadata     jsonb default '{}'::jsonb
) returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.audit_logs (
    actor_id, target_user_id, action, entity_type, entity_id, metadata, created_at
  ) values (
    auth.uid(), p_target_id, p_action, p_entity_type, p_entity_id,
    coalesce(p_metadata, '{}'::jsonb), now()
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. ACTIVER RLS SUR TOUTES LES TABLES (idempotent)
-- ---------------------------------------------------------------------------
alter table public.profiles            enable row level security;
alter table public.wallets             enable row level security;
alter table public.transactions        enable row level security;
alter table public.agents              enable row level security;
alter table public.merchants           enable row level security;
alter table public.kyc_documents       enable row level security;
alter table public.audit_logs          enable row level security;

-- ---------------------------------------------------------------------------
-- 3. RLS POLICIES
-- ---------------------------------------------------------------------------

-- ── profiles ────────────────────────────────────────────────────────────────
drop policy if exists "profiles_select_own"        on public.profiles;
drop policy if exists "profiles_select_backoffice" on public.profiles;
drop policy if exists "profiles_update_own"        on public.profiles;
drop policy if exists "profiles_insert_own"        on public.profiles;

create policy "profiles_insert_own" on public.profiles
  for insert to authenticated
  with check (id = auth.uid());

create policy "profiles_select_own" on public.profiles
  for select to authenticated
  using (
    id = auth.uid()
    or public._is_backoffice()
  );

create policy "profiles_update_own" on public.profiles
  for update to authenticated
  using (
    id = auth.uid()
    or public._is_admin()
  )
  with check (
    id = auth.uid()
    or public._is_admin()
  );

-- ── wallets ─────────────────────────────────────────────────────────────────
drop policy if exists "wallets_select_own"        on public.wallets;
drop policy if exists "wallets_select_backoffice" on public.wallets;
drop policy if exists "wallets_update_own"        on public.wallets;
drop policy if exists "wallets_insert_own"        on public.wallets;

create policy "wallets_insert_own" on public.wallets
  for insert to authenticated
  with check (user_id = auth.uid());

create policy "wallets_select_own" on public.wallets
  for select to authenticated
  using (
    user_id = auth.uid()
    or public._is_backoffice()
  );

create policy "wallets_update_own" on public.wallets
  for update to authenticated
  using (
    user_id = auth.uid()
    or public._is_backoffice()
  );

-- ── transactions ─────────────────────────────────────────────────────────────
drop policy if exists "transactions_select_own"        on public.transactions;
drop policy if exists "transactions_select_backoffice" on public.transactions;
drop policy if exists "transactions_insert_system"     on public.transactions;

create policy "transactions_select_own" on public.transactions
  for select to authenticated
  using (
    sender_id = auth.uid()
    or receiver_id = auth.uid()
    or public._is_backoffice()
  );

create policy "transactions_insert_system" on public.transactions
  for insert to authenticated
  with check (true);  -- contrôlé par les RPC security definer

-- ── agents ───────────────────────────────────────────────────────────────────
drop policy if exists "agents_select_own"        on public.agents;
drop policy if exists "agents_select_backoffice" on public.agents;
drop policy if exists "agents_insert_own"        on public.agents;
drop policy if exists "agents_update_own"        on public.agents;

create policy "agents_insert_own" on public.agents
  for insert to authenticated
  with check (user_id = auth.uid() or public._is_admin());

create policy "agents_select_own" on public.agents
  for select to authenticated
  using (
    user_id = auth.uid()
    or public._is_backoffice()
  );

create policy "agents_update_own" on public.agents
  for update to authenticated
  using (
    user_id = auth.uid()
    or public._is_admin()
  );

-- ── merchants ────────────────────────────────────────────────────────────────
drop policy if exists "merchants_select_own"        on public.merchants;
drop policy if exists "merchants_select_backoffice" on public.merchants;
drop policy if exists "merchants_insert_own"        on public.merchants;
drop policy if exists "merchants_update_own"        on public.merchants;

create policy "merchants_insert_own" on public.merchants
  for insert to authenticated
  with check (user_id = auth.uid() or public._is_admin());

create policy "merchants_select_own" on public.merchants
  for select to authenticated
  using (
    user_id = auth.uid()
    or public._is_backoffice()
  );

create policy "merchants_update_own" on public.merchants
  for update to authenticated
  using (
    user_id = auth.uid()
    or public._is_admin()
  );

-- ── kyc_documents ────────────────────────────────────────────────────────────
drop policy if exists "kyc_select_own"        on public.kyc_documents;
drop policy if exists "kyc_select_backoffice" on public.kyc_documents;
drop policy if exists "kyc_insert_own"        on public.kyc_documents;
drop policy if exists "kyc_update_backoffice" on public.kyc_documents;

create policy "kyc_insert_own" on public.kyc_documents
  for insert to authenticated
  with check (user_id = auth.uid());

create policy "kyc_select_own" on public.kyc_documents
  for select to authenticated
  using (
    user_id = auth.uid()
    or public._is_backoffice()
  );

create policy "kyc_update_backoffice" on public.kyc_documents
  for update to authenticated
  using (public._is_backoffice());

-- ── audit_logs ────────────────────────────────────────────────────────────────
drop policy if exists "audit_select_backoffice" on public.audit_logs;
drop policy if exists "audit_insert_system"     on public.audit_logs;

create policy "audit_select_backoffice" on public.audit_logs
  for select to authenticated
  using (public._is_backoffice());

create policy "audit_insert_system" on public.audit_logs
  for insert to authenticated
  with check (true);  -- contrôlé par _backoffice_audit security definer

-- ── transaction_idempotency ───────────────────────────────────────────────────
drop policy if exists "idempotency_select_own"   on public.transaction_idempotency;
drop policy if exists "idempotency_insert_own"   on public.transaction_idempotency;

create policy "idempotency_select_own" on public.transaction_idempotency
  for select to authenticated
  using (user_id = auth.uid() or public._is_admin());

create policy "idempotency_insert_own" on public.transaction_idempotency
  for insert to authenticated
  with check (true);  -- contrôlé par les RPC

-- =============================================================================
-- 4. RPC SUPPORT
-- =============================================================================

-- ---------------------------------------------------------------------------
-- support_search_users : recherche par nom / téléphone (paginé)
-- ---------------------------------------------------------------------------
create or replace function public.support_search_users(
  p_query  text,
  p_page   int  default 1,
  p_limit  int  default 20
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset int := (greatest(p_page, 1) - 1) * least(p_limit, 100);
  v_limit  int := least(coalesce(p_limit, 20), 100);
  v_total  int;
  v_rows   jsonb;
begin
  if not public._is_backoffice() then
    raise exception 'Accès non autorisé';
  end if;

  select count(*)
    into v_total
  from public.profiles p
  where
    trim(coalesce(p_query, '')) = ''
    or p.full_name  ilike '%' || trim(p_query) || '%'
    or p.phone      ilike '%' || trim(p_query) || '%';

  select jsonb_agg(row_to_json(t))
    into v_rows
  from (
    select
      p.id,
      p.full_name,
      p.phone,
      p.role,
      p.kyc_tier,
      p.status,
      p.created_at,
      w.balance,
      w.is_frozen
    from public.profiles p
    left join public.wallets w on w.user_id = p.id
    where
      trim(coalesce(p_query, '')) = ''
      or p.full_name ilike '%' || trim(p_query) || '%'
      or p.phone     ilike '%' || trim(p_query) || '%'
    order by p.created_at desc
    limit v_limit
    offset v_offset
  ) t;

  return jsonb_build_object(
    'data',  coalesce(v_rows, '[]'::jsonb),
    'total', v_total,
    'page',  greatest(p_page, 1),
    'limit', v_limit
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- support_get_user_details : profil complet + wallet + 20 dernières tx
-- ---------------------------------------------------------------------------
create or replace function public.support_get_user_details(
  p_user_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_profile jsonb;
  v_wallet  jsonb;
  v_txs     jsonb;
  v_agent   jsonb;
  v_merchant jsonb;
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

  select jsonb_agg(row_to_json(t) order by t.created_at desc)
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
    'agent',        v_agent,
    'merchant',     v_merchant
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- support_list_transactions : toutes les transactions paginées + filtres
-- ---------------------------------------------------------------------------
create or replace function public.support_list_transactions(
  p_page      int          default 1,
  p_limit     int          default 20,
  p_user_id   uuid         default null,
  p_type      text         default null,
  p_status    text         default null,
  p_date_from timestamptz  default null,
  p_date_to   timestamptz  default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset int := (greatest(p_page, 1) - 1) * least(p_limit, 100);
  v_limit  int := least(coalesce(p_limit, 20), 100);
  v_total  int;
  v_rows   jsonb;
begin
  if not public._is_backoffice() then
    raise exception 'Accès non autorisé';
  end if;

  select count(*)
    into v_total
  from public.transactions tx
  where
    (p_user_id  is null or tx.sender_id = p_user_id or tx.receiver_id = p_user_id)
    and (p_type   is null or tx.type   = p_type)
    and (p_status is null or tx.status = p_status)
    and (p_date_from is null or tx.created_at >= p_date_from)
    and (p_date_to   is null or tx.created_at <= p_date_to);

  select jsonb_agg(row_to_json(t))
    into v_rows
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
    where
      (p_user_id  is null or tx.sender_id = p_user_id or tx.receiver_id = p_user_id)
      and (p_type   is null or tx.type   = p_type)
      and (p_status is null or tx.status = p_status)
      and (p_date_from is null or tx.created_at >= p_date_from)
      and (p_date_to   is null or tx.created_at <= p_date_to)
    order by tx.created_at desc
    limit v_limit
    offset v_offset
  ) t;

  return jsonb_build_object(
    'data',  coalesce(v_rows, '[]'::jsonb),
    'total', v_total,
    'page',  greatest(p_page, 1),
    'limit', v_limit
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- support_freeze_wallet : geler le wallet d'un utilisateur
-- ---------------------------------------------------------------------------
create or replace function public.support_freeze_wallet(
  p_user_id uuid,
  p_reason  text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public._is_backoffice() then
    raise exception 'Accès non autorisé';
  end if;

  if trim(coalesce(p_reason, '')) = '' then
    raise exception 'La raison est obligatoire';
  end if;

  update public.wallets
     set is_frozen  = true,
         updated_at = now()
   where user_id = p_user_id;

  if not found then
    raise exception 'Wallet introuvable';
  end if;

  perform public._backoffice_audit(
    'freeze_wallet', 'wallet', p_user_id::text, p_user_id,
    jsonb_build_object('reason', p_reason)
  );

  return jsonb_build_object('success', true, 'user_id', p_user_id);
end;
$$;

-- ---------------------------------------------------------------------------
-- support_unfreeze_wallet : dégeler le wallet d'un utilisateur
-- ---------------------------------------------------------------------------
create or replace function public.support_unfreeze_wallet(
  p_user_id uuid,
  p_reason  text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public._is_backoffice() then
    raise exception 'Accès non autorisée';
  end if;

  if trim(coalesce(p_reason, '')) = '' then
    raise exception 'La raison est obligatoire';
  end if;

  update public.wallets
     set is_frozen  = false,
         updated_at = now()
   where user_id = p_user_id;

  if not found then
    raise exception 'Wallet introuvable';
  end if;

  perform public._backoffice_audit(
    'unfreeze_wallet', 'wallet', p_user_id::text, p_user_id,
    jsonb_build_object('reason', p_reason)
  );

  return jsonb_build_object('success', true, 'user_id', p_user_id);
end;
$$;

-- =============================================================================
-- 5. RPC ADMIN
-- =============================================================================

-- ---------------------------------------------------------------------------
-- admin_get_dashboard_stats : statistiques globales
-- ---------------------------------------------------------------------------
create or replace function public.admin_get_dashboard_stats()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_total_users      int;
  v_active_users     int;
  v_total_agents     int;
  v_active_agents    int;
  v_total_merchants  int;
  v_active_merchants int;
  v_today_tx_count   int;
  v_today_volume     numeric;
  v_today_fees       numeric;
  v_total_volume     numeric;
  v_total_fees       numeric;
  v_frozen_wallets   int;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  select count(*), count(*) filter (where status = 'active')
    into v_total_users, v_active_users
  from public.profiles;

  select count(*), count(*) filter (where is_active = true)
    into v_total_agents, v_active_agents
  from public.agents;

  select count(*), count(*) filter (where is_active = true)
    into v_total_merchants, v_active_merchants
  from public.merchants;

  select
    count(*),
    coalesce(sum(amount), 0),
    coalesce(sum(fees), 0)
    into v_today_tx_count, v_today_volume, v_today_fees
  from public.transactions
  where status = 'completed'
    and created_at >= date_trunc('day', now());

  select
    coalesce(sum(amount), 0),
    coalesce(sum(fees), 0)
    into v_total_volume, v_total_fees
  from public.transactions
  where status = 'completed';

  select count(*)
    into v_frozen_wallets
  from public.wallets
  where is_frozen = true;

  return jsonb_build_object(
    'users', jsonb_build_object(
      'total',   v_total_users,
      'active',  v_active_users,
      'frozen_wallets', v_frozen_wallets
    ),
    'agents', jsonb_build_object(
      'total',  v_total_agents,
      'active', v_active_agents
    ),
    'merchants', jsonb_build_object(
      'total',  v_total_merchants,
      'active', v_active_merchants
    ),
    'transactions', jsonb_build_object(
      'today_count',  v_today_tx_count,
      'today_volume', v_today_volume,
      'today_fees',   v_today_fees,
      'total_volume', v_total_volume,
      'total_fees',   v_total_fees
    )
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- admin_list_users : liste paginée de tous les utilisateurs + filtres
-- ---------------------------------------------------------------------------
create or replace function public.admin_list_users(
  p_page   int  default 1,
  p_limit  int  default 20,
  p_role   text default null,
  p_status text default null,
  p_search text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset int := (greatest(p_page, 1) - 1) * least(p_limit, 100);
  v_limit  int := least(coalesce(p_limit, 20), 100);
  v_total  int;
  v_rows   jsonb;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  select count(*)
    into v_total
  from public.profiles p
  where
    (p_role   is null or p.role::text = p_role)
    and (p_status is null or p.status  = p_status)
    and (
      trim(coalesce(p_search, '')) = ''
      or p.full_name ilike '%' || trim(p_search) || '%'
      or p.phone     ilike '%' || trim(p_search) || '%'
    );

  select jsonb_agg(row_to_json(t))
    into v_rows
  from (
    select
      p.id,
      p.full_name,
      p.phone,
      p.role,
      p.kyc_tier,
      p.status,
      p.created_at,
      w.balance,
      w.is_frozen,
      w.currency
    from public.profiles p
    left join public.wallets w on w.user_id = p.id
    where
      (p_role   is null or p.role::text = p_role)
      and (p_status is null or p.status  = p_status)
      and (
        trim(coalesce(p_search, '')) = ''
        or p.full_name ilike '%' || trim(p_search) || '%'
        or p.phone     ilike '%' || trim(p_search) || '%'
      )
    order by p.created_at desc
    limit v_limit
    offset v_offset
  ) t;

  return jsonb_build_object(
    'data',  coalesce(v_rows, '[]'::jsonb),
    'total', v_total,
    'page',  greatest(p_page, 1),
    'limit', v_limit
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- admin_update_user_status : activer / suspendre un compte
-- ---------------------------------------------------------------------------
create or replace function public.admin_update_user_status(
  p_user_id   uuid,
  p_new_status text,   -- 'active' | 'suspended'
  p_reason    text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old_status text;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  if p_new_status not in ('active', 'suspended') then
    raise exception 'Statut invalide. Valeurs acceptées : active, suspended';
  end if;

  if trim(coalesce(p_reason, '')) = '' then
    raise exception 'La raison est obligatoire';
  end if;

  -- Interdire de se modifier soi-même
  if p_user_id = auth.uid() then
    raise exception 'Impossible de modifier son propre statut';
  end if;

  select status into v_old_status
  from public.profiles
  where id = p_user_id;

  if not found then
    raise exception 'Utilisateur introuvable';
  end if;

  update public.profiles
     set status = p_new_status
   where id = p_user_id;

  perform public._backoffice_audit(
    'update_user_status', 'profile', p_user_id::text, p_user_id,
    jsonb_build_object(
      'old_status', v_old_status,
      'new_status', p_new_status,
      'reason',     p_reason
    )
  );

  return jsonb_build_object('success', true, 'user_id', p_user_id, 'new_status', p_new_status);
end;
$$;

-- ---------------------------------------------------------------------------
-- admin_update_user_role : changer le rôle d'un utilisateur
-- ---------------------------------------------------------------------------
create or replace function public.admin_update_user_role(
  p_user_id  uuid,
  p_new_role text,   -- 'user' | 'agent' | 'merchant' | 'support' | 'admin'
  p_reason   text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old_role text;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  if p_new_role not in ('user', 'agent', 'merchant', 'support', 'admin') then
    raise exception 'Rôle invalide';
  end if;

  if trim(coalesce(p_reason, '')) = '' then
    raise exception 'La raison est obligatoire';
  end if;

  if p_user_id = auth.uid() then
    raise exception 'Impossible de modifier son propre rôle';
  end if;

  select role into v_old_role
  from public.profiles
  where id = p_user_id;

  if not found then
    raise exception 'Utilisateur introuvable';
  end if;

  update public.profiles
     set role = p_new_role
   where id = p_user_id;

  perform public._backoffice_audit(
    'update_user_role', 'profile', p_user_id::text, p_user_id,
    jsonb_build_object(
      'old_role', v_old_role,
      'new_role', p_new_role,
      'reason',   p_reason
    )
  );

  return jsonb_build_object('success', true, 'user_id', p_user_id, 'new_role', p_new_role);
end;
$$;

-- ---------------------------------------------------------------------------
-- admin_list_agents : liste paginée des agents
-- ---------------------------------------------------------------------------
create or replace function public.admin_list_agents(
  p_page      int  default 1,
  p_limit     int  default 20,
  p_status    text default null,    -- 'pending' | 'approved' | 'rejected'
  p_is_active boolean default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset int := (greatest(p_page, 1) - 1) * least(p_limit, 100);
  v_limit  int := least(coalesce(p_limit, 20), 100);
  v_total  int;
  v_rows   jsonb;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  select count(*)
    into v_total
  from public.agents a
  where
    (p_status    is null or a.status    = p_status)
    and (p_is_active is null or a.is_active = p_is_active);

  select jsonb_agg(row_to_json(t))
    into v_rows
  from (
    select
      a.id,
      a.user_id,
      p.full_name,
      p.phone,
      a.shop_name,
      a.district,
      a.address,
      a.commission_balance,
      a.status,
      a.is_active,
      a.created_at,
      w.balance
    from public.agents a
    join public.profiles p on p.id = a.user_id
    left join public.wallets w on w.user_id = a.user_id
    where
      (p_status    is null or a.status    = p_status)
      and (p_is_active is null or a.is_active = p_is_active)
    order by a.created_at desc
    limit v_limit
    offset v_offset
  ) t;

  return jsonb_build_object(
    'data',  coalesce(v_rows, '[]'::jsonb),
    'total', v_total,
    'page',  greatest(p_page, 1),
    'limit', v_limit
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- admin_update_agent_status : approuver / désactiver un agent
-- ---------------------------------------------------------------------------
create or replace function public.admin_update_agent_status(
  p_agent_id  uuid,
  p_status    text,     -- 'pending' | 'approved' | 'rejected'
  p_is_active boolean,
  p_reason    text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  if p_status not in ('pending', 'approved', 'rejected') then
    raise exception 'Statut agent invalide';
  end if;

  if trim(coalesce(p_reason, '')) = '' then
    raise exception 'La raison est obligatoire';
  end if;

  update public.agents
     set status    = p_status,
         is_active = p_is_active,
         updated_at = now()
   where id = p_agent_id;

  if not found then
    raise exception 'Agent introuvable';
  end if;

  perform public._backoffice_audit(
    'update_agent_status', 'agent', p_agent_id::text, null,
    jsonb_build_object(
      'new_status',    p_status,
      'new_is_active', p_is_active,
      'reason',        p_reason
    )
  );

  return jsonb_build_object('success', true, 'agent_id', p_agent_id);
end;
$$;

-- ---------------------------------------------------------------------------
-- admin_list_merchants : liste paginée des marchands
-- ---------------------------------------------------------------------------
create or replace function public.admin_list_merchants(
  p_page      int     default 1,
  p_limit     int     default 20,
  p_is_active boolean default null,
  p_search    text    default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset int := (greatest(p_page, 1) - 1) * least(p_limit, 100);
  v_limit  int := least(coalesce(p_limit, 20), 100);
  v_total  int;
  v_rows   jsonb;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  select count(*)
    into v_total
  from public.merchants m
  join public.profiles p on p.id = m.user_id
  where
    (p_is_active is null or m.is_active = p_is_active)
    and (
      trim(coalesce(p_search, '')) = ''
      or m.business_name ilike '%' || trim(p_search) || '%'
      or p.phone         ilike '%' || trim(p_search) || '%'
    );

  select jsonb_agg(row_to_json(t))
    into v_rows
  from (
    select
      m.id,
      m.user_id,
      p.full_name,
      p.phone,
      m.business_name,
      m.category,
      m.commission_rate,
      m.qr_code,
      m.is_active,
      m.created_at,
      w.balance
    from public.merchants m
    join public.profiles p on p.id = m.user_id
    left join public.wallets w on w.user_id = m.user_id
    where
      (p_is_active is null or m.is_active = p_is_active)
      and (
        trim(coalesce(p_search, '')) = ''
        or m.business_name ilike '%' || trim(p_search) || '%'
        or p.phone         ilike '%' || trim(p_search) || '%'
      )
    order by m.created_at desc
    limit v_limit
    offset v_offset
  ) t;

  return jsonb_build_object(
    'data',  coalesce(v_rows, '[]'::jsonb),
    'total', v_total,
    'page',  greatest(p_page, 1),
    'limit', v_limit
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- admin_update_merchant_status : activer / désactiver un marchand
-- ---------------------------------------------------------------------------
create or replace function public.admin_update_merchant_status(
  p_merchant_id uuid,
  p_is_active   boolean,
  p_reason      text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  if trim(coalesce(p_reason, '')) = '' then
    raise exception 'La raison est obligatoire';
  end if;

  update public.merchants
     set is_active  = p_is_active,
         updated_at = now()
   where id = p_merchant_id;

  if not found then
    raise exception 'Marchand introuvable';
  end if;

  perform public._backoffice_audit(
    'update_merchant_status', 'merchant', p_merchant_id::text, null,
    jsonb_build_object(
      'new_is_active', p_is_active,
      'reason',        p_reason
    )
  );

  return jsonb_build_object('success', true, 'merchant_id', p_merchant_id);
end;
$$;

-- ---------------------------------------------------------------------------
-- admin_get_audit_logs : journal d'audit paginé + filtres
-- ---------------------------------------------------------------------------
create or replace function public.admin_get_audit_logs(
  p_page        int  default 1,
  p_limit       int  default 50,
  p_actor_id    uuid default null,
  p_target_id   uuid default null,
  p_entity_type text default null,
  p_action      text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset int := (greatest(p_page, 1) - 1) * least(p_limit, 200);
  v_limit  int := least(coalesce(p_limit, 50), 200);
  v_total  int;
  v_rows   jsonb;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  select count(*)
    into v_total
  from public.audit_logs l
  where
    (p_actor_id    is null or l.actor_id       = p_actor_id)
    and (p_target_id   is null or l.target_user_id = p_target_id)
    and (p_entity_type is null or l.entity_type    = p_entity_type)
    and (p_action      is null or l.action         = p_action);

  select jsonb_agg(row_to_json(t))
    into v_rows
  from (
    select
      l.id,
      l.action,
      l.entity_type,
      l.entity_id,
      l.metadata,
      l.created_at,
      ap.full_name as actor_name,
      ap.role      as actor_role,
      tp.full_name as target_name
    from public.audit_logs l
    left join public.profiles ap on ap.id = l.actor_id
    left join public.profiles tp on tp.id = l.target_user_id
    where
      (p_actor_id    is null or l.actor_id       = p_actor_id)
      and (p_target_id   is null or l.target_user_id = p_target_id)
      and (p_entity_type is null or l.entity_type    = p_entity_type)
      and (p_action      is null or l.action         = p_action)
    order by l.created_at desc
    limit v_limit
    offset v_offset
  ) t;

  return jsonb_build_object(
    'data',  coalesce(v_rows, '[]'::jsonb),
    'total', v_total,
    'page',  greatest(p_page, 1),
    'limit', v_limit
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- admin_adjust_wallet_balance : ajustement manuel exceptionnel
-- (correction d'erreur, remboursement, etc.)
-- ---------------------------------------------------------------------------
create or replace function public.admin_adjust_wallet_balance(
  p_user_id uuid,
  p_amount  numeric,   -- positif = crédit, négatif = débit
  p_reason  text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_wallet     record;
  v_reference  text := public._tx_reference();
  v_tx_id      uuid := gen_random_uuid();
  v_tx_type    text;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  if p_amount = 0 then
    raise exception 'Le montant ne peut pas être zéro';
  end if;

  if trim(coalesce(p_reason, '')) = '' then
    raise exception 'La raison est obligatoire';
  end if;

  select id, balance, coalesce(locked_balance, 0) as locked_balance
    into v_wallet
  from public.wallets
  where user_id = p_user_id
  for update;

  if not found then
    raise exception 'Wallet introuvable';
  end if;

  -- Vérifier qu'un débit ne passe pas en négatif
  if p_amount < 0 and (v_wallet.balance + p_amount) < 0 then
    raise exception 'Solde insuffisant pour cet ajustement';
  end if;

  v_tx_type := case when p_amount > 0 then 'adjustment_credit' else 'adjustment_debit' end;

  update public.wallets
     set balance    = balance + p_amount,
         updated_at = now()
   where id = v_wallet.id;

  insert into public.transactions (
    id, reference, sender_id, receiver_id,
    amount, fees, currency, type, status,
    description, metadata, created_at
  ) values (
    v_tx_id, v_reference,
    case when p_amount < 0 then p_user_id else null end,
    case when p_amount > 0 then p_user_id else null end,
    abs(p_amount), 0, 'XAF',
    v_tx_type, 'completed',
    p_reason,
    jsonb_build_object('admin_id', auth.uid(), 'adjustment', p_amount),
    now()
  );

  perform public._backoffice_audit(
    'adjust_wallet_balance', 'wallet', p_user_id::text, p_user_id,
    jsonb_build_object(
      'amount',    p_amount,
      'reason',    p_reason,
      'reference', v_reference
    )
  );

  return jsonb_build_object(
    'success',       true,
    'user_id',       p_user_id,
    'adjustment',    p_amount,
    'new_balance',   v_wallet.balance + p_amount,
    'reference',     v_reference,
    'transaction_id', v_tx_id
  );
end;
$$;

-- =============================================================================
-- 6. PERMISSIONS
-- =============================================================================

-- Révoquer l'accès public sur toutes les nouvelles fonctions
revoke all on function public._current_user_role()                                                                   from public;
revoke all on function public._is_backoffice()                                                                       from public;
revoke all on function public._is_admin()                                                                            from public;
revoke all on function public._backoffice_audit(text, text, text, uuid, jsonb)                                       from public;
revoke all on function public.support_search_users(text, int, int)                                                   from public;
revoke all on function public.support_get_user_details(uuid)                                                         from public;
revoke all on function public.support_list_transactions(int, int, uuid, text, text, timestamptz, timestamptz)        from public;
revoke all on function public.support_freeze_wallet(uuid, text)                                                      from public;
revoke all on function public.support_unfreeze_wallet(uuid, text)                                                    from public;
revoke all on function public.admin_get_dashboard_stats()                                                            from public;
revoke all on function public.admin_list_users(int, int, text, text, text)                                           from public;
revoke all on function public.admin_update_user_status(uuid, text, text)                                             from public;
revoke all on function public.admin_update_user_role(uuid, text, text)                                               from public;
revoke all on function public.admin_list_agents(int, int, text, boolean)                                             from public;
revoke all on function public.admin_update_agent_status(uuid, text, boolean, text)                                   from public;
revoke all on function public.admin_list_merchants(int, int, boolean, text)                                          from public;
revoke all on function public.admin_update_merchant_status(uuid, boolean, text)                                      from public;
revoke all on function public.admin_get_audit_logs(int, int, uuid, uuid, text, text)                                 from public;
revoke all on function public.admin_adjust_wallet_balance(uuid, numeric, text)                                       from public;

-- Autoriser les utilisateurs authentifiés (la vérification du rôle est dans le corps de chaque fonction)
grant execute on function public._current_user_role()                                                                to authenticated;
grant execute on function public._is_backoffice()                                                                    to authenticated;
grant execute on function public._is_admin()                                                                         to authenticated;
grant execute on function public.support_search_users(text, int, int)                                                to authenticated;
grant execute on function public.support_get_user_details(uuid)                                                      to authenticated;
grant execute on function public.support_list_transactions(int, int, uuid, text, text, timestamptz, timestamptz)     to authenticated;
grant execute on function public.support_freeze_wallet(uuid, text)                                                   to authenticated;
grant execute on function public.support_unfreeze_wallet(uuid, text)                                                 to authenticated;
grant execute on function public.admin_get_dashboard_stats()                                                         to authenticated;
grant execute on function public.admin_list_users(int, int, text, text, text)                                        to authenticated;
grant execute on function public.admin_update_user_status(uuid, text, text)                                          to authenticated;
grant execute on function public.admin_update_user_role(uuid, text, text)                                            to authenticated;
grant execute on function public.admin_list_agents(int, int, text, boolean)                                          to authenticated;
grant execute on function public.admin_update_agent_status(uuid, text, boolean, text)                                to authenticated;
grant execute on function public.admin_list_merchants(int, int, boolean, text)                                       to authenticated;
grant execute on function public.admin_update_merchant_status(uuid, boolean, text)                                   to authenticated;
grant execute on function public.admin_get_audit_logs(int, int, uuid, uuid, text, text)                              to authenticated;
grant execute on function public.admin_adjust_wallet_balance(uuid, numeric, text)                                    to authenticated;