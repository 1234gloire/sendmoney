alter table if exists public.merchants
  add column if not exists public_code text;

create or replace function public._generate_merchant_public_code()
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text;
begin
  loop
    v_code := 'MCH-' || upper(
      substr(encode(extensions.gen_random_bytes(4), 'hex'), 1, 8)
    );

    exit when not exists (
      select 1
      from public.merchants
      where public_code = v_code
    );
  end loop;

  return v_code;
end;
$$;

update public.merchants
   set public_code = case
     when coalesce(trim(qr_code), '') ~* '^mch-[a-z0-9]{8}$' then upper(trim(qr_code))
     else public._generate_merchant_public_code()
   end
 where coalesce(trim(public_code), '') = '';

update public.merchants
   set public_code = upper(trim(public_code))
 where coalesce(trim(public_code), '') <> '';

update public.merchants
   set qr_code = public_code
 where coalesce(trim(qr_code), '') is distinct from coalesce(trim(public_code), '');

alter table if exists public.merchants
  alter column public_code set not null;

create unique index if not exists idx_merchants_public_code
  on public.merchants (public_code);

create or replace function public._ensure_merchant_qr_code()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if coalesce(trim(new.public_code), '') = '' then
    new.public_code := public._generate_merchant_public_code();
  else
    new.public_code := upper(trim(new.public_code));
  end if;

  if new.public_code !~ '^MCH-[A-Z0-9]{8}$' then
    raise exception 'Code marchand invalide';
  end if;

  new.qr_code := new.public_code;
  return new;
end;
$$;

create or replace function public.admin_list_merchants(
  p_page      int default 1,
  p_limit     int default 20,
  p_search    text default '',
  p_is_active boolean default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  return public.admin_list_merchants(
    p_page,
    p_limit,
    p_search,
    null,
    p_is_active
  );
end;
$$;

create or replace function public.admin_list_merchants(
  p_page      int default 1,
  p_limit     int default 20,
  p_search    text default '',
  p_status    text default null,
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
  from public.merchants m
  join public.profiles p on p.id = m.user_id
  where
    (p_is_active is null or m.is_active = p_is_active)
    and (
      trim(coalesce(p_status, '')) = ''
      or m.status = trim(p_status)
    )
    and (
      trim(coalesce(p_search, '')) = ''
      or m.business_name ilike '%' || trim(p_search) || '%'
      or p.phone         ilike '%' || trim(p_search) || '%'
      or m.public_code   ilike '%' || trim(p_search) || '%'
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
      m.status,
      m.public_code,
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
        trim(coalesce(p_status, '')) = ''
        or m.status = trim(p_status)
      )
      and (
        trim(coalesce(p_search, '')) = ''
        or m.business_name ilike '%' || trim(p_search) || '%'
        or p.phone         ilike '%' || trim(p_search) || '%'
        or m.public_code   ilike '%' || trim(p_search) || '%'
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
