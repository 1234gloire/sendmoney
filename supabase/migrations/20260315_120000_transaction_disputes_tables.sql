-- ============================================================================
-- TRANSACTION DISPUTES — Tables, index, RLS
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. transaction_disputes
-- ---------------------------------------------------------------------------
create table if not exists public.transaction_disputes (
  id              uuid primary key default gen_random_uuid(),
  transaction_id  uuid not null references public.transactions (id) on delete restrict,
  reporter_id     uuid not null references public.profiles (id) on delete cascade,
  type            text not null,   -- wrong_recipient | cash_not_received | merchant_dispute | double_attempt | other
  description     text not null,
  status          text not null default 'open',  -- open | investigating | resolved | rejected | reversed
  assigned_to     uuid references public.profiles (id) on delete set null,
  resolution_note text,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),

  constraint chk_dispute_type   check (type   in ('wrong_recipient','cash_not_received','merchant_dispute','double_attempt','other')),
  constraint chk_dispute_status check (status in ('open','investigating','resolved','rejected','reversed'))
);

create index if not exists idx_disputes_reporter    on public.transaction_disputes (reporter_id, created_at desc);
create index if not exists idx_disputes_transaction on public.transaction_disputes (transaction_id);
create index if not exists idx_disputes_status      on public.transaction_disputes (status, created_at desc);
create index if not exists idx_disputes_assigned    on public.transaction_disputes (assigned_to);

create trigger trg_disputes_updated_at
  before update on public.transaction_disputes
  for each row execute function public._touch_updated_at();

alter table public.transaction_disputes enable row level security;

-- Client : voir ses propres dossiers
create policy "disputes_select_own"
  on public.transaction_disputes for select
  using (reporter_id = auth.uid());

-- Client : créer un dossier
create policy "disputes_insert_own"
  on public.transaction_disputes for insert
  with check (reporter_id = auth.uid());

-- Backoffice : tout voir
create policy "disputes_select_backoffice"
  on public.transaction_disputes for select
  using (public._is_backoffice());

-- Backoffice : mettre à jour (statut, assigned_to, resolution_note)
create policy "disputes_update_backoffice"
  on public.transaction_disputes for update
  using (public._is_backoffice());

-- ---------------------------------------------------------------------------
-- 2. dispute_notes
-- ---------------------------------------------------------------------------
create table if not exists public.dispute_notes (
  id          uuid primary key default gen_random_uuid(),
  dispute_id  uuid not null references public.transaction_disputes (id) on delete cascade,
  author_id   uuid not null references public.profiles (id) on delete cascade,
  content     text not null,
  is_internal boolean not null default false,  -- true = backoffice seulement
  created_at  timestamptz not null default now()
);

create index if not exists idx_dispute_notes_dispute on public.dispute_notes (dispute_id, created_at asc);

alter table public.dispute_notes enable row level security;

-- Client : voir les notes non-internes de ses dossiers
create policy "notes_select_own_public"
  on public.dispute_notes for select
  using (
    is_internal = false
    and exists (
      select 1 from public.transaction_disputes d
      where d.id = dispute_id and d.reporter_id = auth.uid()
    )
  );

-- Backoffice : tout voir
create policy "notes_select_backoffice"
  on public.dispute_notes for select
  using (public._is_backoffice());

-- Backoffice : ajouter des notes
create policy "notes_insert_backoffice"
  on public.dispute_notes for insert
  with check (public._is_backoffice() and author_id = auth.uid());

-- ---------------------------------------------------------------------------
-- 3. transaction_reversals
-- ---------------------------------------------------------------------------
create table if not exists public.transaction_reversals (
  id                       uuid primary key default gen_random_uuid(),
  dispute_id               uuid not null references public.transaction_disputes (id) on delete restrict,
  original_transaction_id  uuid not null references public.transactions (id) on delete restrict,
  reversal_transaction_id  uuid references public.transactions (id) on delete set null,
  executed_by              uuid not null references public.profiles (id) on delete restrict,
  reason                   text not null,
  created_at               timestamptz not null default now()
);

create index if not exists idx_reversals_dispute     on public.transaction_reversals (dispute_id);
create index if not exists idx_reversals_original_tx on public.transaction_reversals (original_transaction_id);

alter table public.transaction_reversals enable row level security;

-- Client : voir ses propres reversals
create policy "reversals_select_own"
  on public.transaction_reversals for select
  using (
    exists (
      select 1 from public.transaction_disputes d
      where d.id = dispute_id and d.reporter_id = auth.uid()
    )
  );

-- Backoffice : tout voir
create policy "reversals_select_backoffice"
  on public.transaction_reversals for select
  using (public._is_backoffice());
