-- Remittance foundations — corridor transfrontalier (ex: Sénégal XOF -> Congo XAF)
-- Couche data + machine à états. Aucun appel pawaPay ici : les transitions
-- "collected" / "completed" / "failed" sont déclenchées par les Edge Functions
-- (service_role) qui parlent à pawaPay. Le client ne fait que demander un devis.
--
-- Machine à états :
--   quoted ──► collecting ──► collected ──► disbursing ──► completed
--      │            │             │             │
--      ├─ expired   ├─ failed     │             ├─ failed ──► refund_pending ──► refunded
--      └─ cancelled └─ failed     └─ failed                                  └─► failed
--
-- États terminaux : completed · failed · refunded · expired · cancelled

-- ─── Corridors (config taux/frais — jamais de valeurs en dur dans le code) ──────

create table if not exists public.remittance_corridors (
  id uuid primary key default gen_random_uuid(),
  send_country text not null,            -- ISO 3166-1 alpha-3, ex: 'SEN'
  send_currency text not null,           -- ISO 4217, ex: 'XOF'
  receive_country text not null,         -- ex: 'COG'
  receive_currency text not null,        -- ex: 'XAF'
  -- Taux appliqué au client : 1 unité send_currency = fx_rate unités receive_currency.
  -- XOF<->XAF sont arrimés à l'euro au même taux, donc ~1.0 ; le champ existe pour
  -- couvrir d'autres corridors et la marge éventuelle.
  fx_rate numeric(18, 8) not null default 1,
  fee_percent numeric(6, 4) not null default 0,   -- ex: 0.0150 = 1.5 %
  fee_fixed numeric(18, 2) not null default 0,     -- frais fixe en send_currency
  fee_min numeric(18, 2) not null default 0,
  min_amount numeric(18, 2) not null default 0,    -- en send_currency
  max_amount numeric(18, 2),                        -- en send_currency, null = illimité
  quote_ttl_seconds integer not null default 300,  -- durée de validité d'un devis
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint uq_remittance_corridor unique (send_country, receive_country, send_currency, receive_currency)
);

alter table public.remittance_corridors enable row level security;

create index if not exists idx_remittance_corridors_active
  on public.remittance_corridors (is_active, send_country, receive_country);

-- Corridor initial Sénégal -> Congo-Brazzaville (1:1, frais à ajuster).
insert into public.remittance_corridors (
  send_country, send_currency, receive_country, receive_currency,
  fx_rate, fee_percent, fee_fixed, fee_min, min_amount, max_amount, quote_ttl_seconds, is_active
) values (
  'SEN', 'XOF', 'COG', 'XAF',
  1, 0.0150, 0, 100, 500, 1000000, 300, true
)
on conflict (send_country, receive_country, send_currency, receive_currency) do nothing;

-- ─── Remittances (l'état de chaque transfert) ──────────────────────────────────

create table if not exists public.remittances (
  id uuid primary key default gen_random_uuid(),
  reference text not null unique,
  sender_id uuid not null references auth.users (id) on delete cascade,
  corridor_id uuid not null references public.remittance_corridors (id),

  status text not null default 'quoted',
  -- quoted | collecting | collected | disbursing | completed
  --        | refund_pending | refunded | failed | expired | cancelled

  -- Montants côté expéditeur (send_currency)
  send_currency text not null,
  send_amount numeric(18, 2) not null,          -- montant net transféré (hors frais)
  fee_amount numeric(18, 2) not null default 0, -- frais facturés à l'expéditeur
  total_charged numeric(18, 2) not null,        -- send_amount + fee_amount (ce qui est collecté)

  -- Montants côté bénéficiaire (receive_currency)
  receive_currency text not null,
  fx_rate numeric(18, 8) not null,
  receive_amount numeric(18, 2) not null,       -- send_amount * fx_rate

  -- Bénéficiaire
  recipient_phone text not null,                -- MSISDN format pawaPay (indicatif inclus)
  recipient_first_name text,
  recipient_last_name text,
  recipient_provider text,                      -- ex: 'MTN_MOMO_COG' (rempli via active-configuration)

  -- Références pawaPay (deposit côté send, remittance/payout côté receive)
  pawapay_deposit_id text,                      -- UUIDv4 idempotent côté collecte
  pawapay_remittance_id text,                   -- UUIDv4 idempotent côté décaissement
  failure_code text,
  failure_message text,

  -- Lien vers la transaction wallet interne (débit expéditeur), si l'expéditeur
  -- est crédité depuis son wallet plutôt que par deposit pawaPay externe.
  transaction_id uuid,

  metadata jsonb not null default '{}'::jsonb,

  quote_expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  collected_at timestamptz,
  disbursed_at timestamptz,
  completed_at timestamptz,
  failed_at timestamptz,
  refunded_at timestamptz,
  cancelled_at timestamptz
);

alter table public.remittances enable row level security;

create index if not exists idx_remittances_sender
  on public.remittances (sender_id, created_at desc);
create index if not exists idx_remittances_status
  on public.remittances (status, quote_expires_at);
create unique index if not exists idx_remittances_pawapay_deposit
  on public.remittances (pawapay_deposit_id) where pawapay_deposit_id is not null;
create unique index if not exists idx_remittances_pawapay_remittance
  on public.remittances (pawapay_remittance_id) where pawapay_remittance_id is not null;

-- L'expéditeur peut lire ses propres remittances (lecture seule ; toute écriture
-- passe par les RPC security definer / les Edge Functions service_role).
drop policy if exists remittances_select_own on public.remittances;
create policy remittances_select_own
  on public.remittances for select
  to authenticated
  using (auth.uid() = sender_id);

-- ─── Piste d'audit (chaque transition d'état) ──────────────────────────────────

create table if not exists public.remittance_events (
  id uuid primary key default gen_random_uuid(),
  remittance_id uuid not null references public.remittances (id) on delete cascade,
  from_status text,
  to_status text not null,
  source text not null default 'system',  -- 'client' | 'edge' | 'webhook' | 'system'
  detail jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table public.remittance_events enable row level security;

create index if not exists idx_remittance_events_remittance
  on public.remittance_events (remittance_id, created_at);

-- ─── Helper : transitions valides de la machine à états ─────────────────────────

create or replace function public._remittance_can_transition(
  p_from text,
  p_to text
) returns boolean
language sql
immutable
as $$
  select case p_from
    when 'quoted'         then p_to in ('collecting', 'expired', 'cancelled')
    when 'collecting'     then p_to in ('collected', 'failed')
    when 'collected'      then p_to in ('disbursing', 'refund_pending', 'failed')
    when 'disbursing'     then p_to in ('completed', 'refund_pending', 'failed')
    when 'refund_pending' then p_to in ('refunded', 'failed')
    else false  -- états terminaux : completed, refunded, failed, expired, cancelled
  end;
$$;

-- ─── Helper : applique une transition + journalise (service_role / interne) ─────
-- Appelée par les Edge Functions (service_role) après les callbacks pawaPay.
-- Idempotente sur l'état cible : si déjà dans p_to, ne rejoue pas.

create or replace function public._remittance_apply_transition(
  p_remittance_id uuid,
  p_to text,
  p_source text default 'system',
  p_detail jsonb default '{}'::jsonb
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
    raise exception 'Remittance introuvable';
  end if;

  -- Idempotence : transition déjà appliquée
  if v_rem.status = p_to then
    return jsonb_build_object('success', true, 'status', p_to, 'idempotent', true);
  end if;

  if not public._remittance_can_transition(v_rem.status, p_to) then
    raise exception 'Transition invalide: % -> %', v_rem.status, p_to;
  end if;

  update public.remittances
     set status = p_to,
         failure_code = coalesce(p_detail->>'failure_code', failure_code),
         failure_message = coalesce(p_detail->>'failure_message', failure_message),
         pawapay_deposit_id = coalesce(p_detail->>'pawapay_deposit_id', pawapay_deposit_id),
         pawapay_remittance_id = coalesce(p_detail->>'pawapay_remittance_id', pawapay_remittance_id),
         collected_at = case when p_to = 'collected' then now() else collected_at end,
         disbursed_at = case when p_to = 'disbursing' then now() else disbursed_at end,
         completed_at = case when p_to = 'completed' then now() else completed_at end,
         failed_at = case when p_to = 'failed' then now() else failed_at end,
         refunded_at = case when p_to = 'refunded' then now() else refunded_at end,
         cancelled_at = case when p_to = 'cancelled' then now() else cancelled_at end,
         updated_at = now()
   where id = p_remittance_id;

  insert into public.remittance_events (remittance_id, from_status, to_status, source, detail)
  values (p_remittance_id, v_rem.status, p_to, p_source, coalesce(p_detail, '{}'::jsonb));

  return jsonb_build_object('success', true, 'status', p_to, 'from', v_rem.status);
end;
$$;

-- ─── Helper : calcul devis (taux + frais) à partir d'un corridor ────────────────

create or replace function public._remittance_quote_amounts(
  p_corridor public.remittance_corridors,
  p_send_amount numeric
) returns jsonb
language plpgsql
immutable
as $$
declare
  v_fee numeric;
begin
  v_fee := greatest(
    p_corridor.fee_fixed + (p_send_amount * p_corridor.fee_percent),
    p_corridor.fee_min
  );
  v_fee := round(v_fee, 2);

  return jsonb_build_object(
    'send_amount', round(p_send_amount, 2),
    'fee_amount', v_fee,
    'total_charged', round(p_send_amount + v_fee, 2),
    'fx_rate', p_corridor.fx_rate,
    'receive_amount', round(p_send_amount * p_corridor.fx_rate, 2)
  );
end;
$$;

-- ─── RPC client : créer un devis de remittance (état 'quoted') ──────────────────
-- N'engage AUCUN mouvement d'argent. Fige le taux + frais pendant quote_ttl_seconds.
-- La collecte/décaissement sont déclenchés ensuite par l'Edge Function après
-- validation PIN + appel pawaPay.

create or replace function public.create_remittance_quote(
  p_sender_id uuid,
  p_send_amount numeric,
  p_recipient_phone text,
  p_recipient_first_name text default null,
  p_recipient_last_name text default null,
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
    recipient_phone, recipient_first_name, recipient_last_name,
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
    trim(p_recipient_phone), p_recipient_first_name, p_recipient_last_name,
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

-- ─── Permissions ───────────────────────────────────────────────────────────────

revoke all on function public.create_remittance_quote(uuid, numeric, text, text, text, text, text) from public;
grant execute on function public.create_remittance_quote(uuid, numeric, text, text, text, text, text) to authenticated;

-- Helpers internes : réservés au service_role (Edge Functions). Pas d'accès client.
revoke all on function public._remittance_apply_transition(uuid, text, text, jsonb) from public;
revoke all on function public._remittance_can_transition(text, text) from public;
revoke all on function public._remittance_quote_amounts(public.remittance_corridors, numeric) from public;
