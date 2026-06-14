create extension if not exists pgcrypto;

do $$
begin
  if exists (select 1 from pg_type where typname = 'user_role') then
    execute 'alter type public.user_role add value if not exists ''support''';
    execute 'alter type public.user_role add value if not exists ''admin''';
  end if;
end
$$;

create or replace function public._touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create table if not exists public.agents (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles (id) on delete cascade,
  shop_name text not null,
  phone text,
  district text,
  address text,
  latitude numeric(10, 7),
  longitude numeric(10, 7),
  commission_balance numeric(18, 2) not null default 0,
  status text not null default 'pending',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table if exists public.agents
  add column if not exists user_id uuid references public.profiles (id) on delete cascade,
  add column if not exists shop_name text,
  add column if not exists phone text,
  add column if not exists district text,
  add column if not exists address text,
  add column if not exists latitude numeric(10, 7),
  add column if not exists longitude numeric(10, 7),
  add column if not exists commission_balance numeric(18, 2) not null default 0,
  add column if not exists status text not null default 'pending',
  add column if not exists is_active boolean not null default true,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

create table if not exists public.merchants (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles (id) on delete cascade,
  business_name text not null,
  phone text not null,
  qr_code text unique,
  category text,
  commission_rate numeric(8, 4) not null default 0.5000,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table if exists public.merchants
  add column if not exists user_id uuid references public.profiles (id) on delete cascade,
  add column if not exists business_name text,
  add column if not exists phone text,
  add column if not exists qr_code text,
  add column if not exists category text,
  add column if not exists commission_rate numeric(8, 4) not null default 0.5000,
  add column if not exists is_active boolean not null default true,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

create table if not exists public.kyc_documents (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  document_type text not null,
  document_number text,
  file_path text not null,
  status text not null default 'pending',
  reviewed_by uuid references public.profiles (id) on delete set null,
  reviewed_at timestamptz,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table if exists public.kyc_documents
  add column if not exists user_id uuid references public.profiles (id) on delete cascade,
  add column if not exists document_type text,
  add column if not exists document_number text,
  add column if not exists file_path text,
  add column if not exists status text not null default 'pending',
  add column if not exists reviewed_by uuid references public.profiles (id) on delete set null,
  add column if not exists reviewed_at timestamptz,
  add column if not exists metadata jsonb not null default '{}'::jsonb,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

create table if not exists public.audit_logs (
  id bigserial primary key,
  actor_id uuid references public.profiles (id) on delete set null,
  target_user_id uuid references public.profiles (id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table if exists public.audit_logs
  add column if not exists actor_id uuid references public.profiles (id) on delete set null,
  add column if not exists target_user_id uuid references public.profiles (id) on delete set null,
  add column if not exists action text,
  add column if not exists entity_type text,
  add column if not exists entity_id text,
  add column if not exists metadata jsonb not null default '{}'::jsonb,
  add column if not exists created_at timestamptz not null default now();

create index if not exists idx_agents_user_id on public.agents (user_id);
create index if not exists idx_agents_phone on public.agents (phone);
create index if not exists idx_agents_status on public.agents (status);
create index if not exists idx_merchants_user_id on public.merchants (user_id);
create index if not exists idx_merchants_phone on public.merchants (phone);
create index if not exists idx_merchants_qr_code on public.merchants (qr_code);
create index if not exists idx_kyc_documents_user_id on public.kyc_documents (user_id);
create index if not exists idx_kyc_documents_status on public.kyc_documents (status);
create index if not exists idx_audit_logs_actor_id on public.audit_logs (actor_id);
create index if not exists idx_audit_logs_target_user_id on public.audit_logs (target_user_id);
create index if not exists idx_audit_logs_created_at on public.audit_logs (created_at desc);

create or replace function public._ensure_merchant_qr_code()
returns trigger
language plpgsql
as $$
begin
  if coalesce(trim(new.qr_code), '') = '' then
    new.qr_code := 'merchant:' || new.user_id::text;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_agents_touch_updated_at on public.agents;
create trigger trg_agents_touch_updated_at
before update on public.agents
for each row
execute function public._touch_updated_at();

drop trigger if exists trg_merchants_touch_updated_at on public.merchants;
create trigger trg_merchants_touch_updated_at
before update on public.merchants
for each row
execute function public._touch_updated_at();

drop trigger if exists trg_kyc_documents_touch_updated_at on public.kyc_documents;
create trigger trg_kyc_documents_touch_updated_at
before update on public.kyc_documents
for each row
execute function public._touch_updated_at();

drop trigger if exists trg_merchants_qr_code on public.merchants;
create trigger trg_merchants_qr_code
before insert or update on public.merchants
for each row
execute function public._ensure_merchant_qr_code();
