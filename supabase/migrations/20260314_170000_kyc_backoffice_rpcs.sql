-- Migration: KYC review RPCs for backoffice admin

-- ── admin_list_kyc_documents ──────────────────────────────────────────────────
-- Returns paginated list of KYC submissions with user info.
-- p_status: null = all, 'pending', 'approved', 'rejected'
-- p_user_id: optional filter by user

create or replace function public.admin_list_kyc_documents(
  p_page    int  default 1,
  p_limit   int  default 20,
  p_status  text default null,
  p_user_id uuid default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offset int  := (p_page - 1) * p_limit;
  v_total  int;
  v_data   jsonb;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  select count(*)
    into v_total
  from public.kyc_documents k
  where (p_status  is null or k.status   = p_status)
    and (p_user_id is null or k.user_id  = p_user_id);

  with docs as (
    select
      k.id,
      k.user_id,
      p.full_name                    as user_full_name,
      p.phone                        as user_phone,
      p.kyc_tier::text               as current_kyc_tier,
      k.document_type,
      k.document_number,
      k.file_path,
      k.status,
      k.metadata,
      k.created_at,
      k.reviewed_at,
      rev.full_name                  as reviewed_by_name
    from public.kyc_documents k
    join public.profiles p       on p.id = k.user_id
    left join public.profiles rev on rev.id = k.reviewed_by
    where (p_status  is null or k.status  = p_status)
      and (p_user_id is null or k.user_id = p_user_id)
    order by
      -- pending first, then most recent
      case when k.status = 'pending' then 0 else 1 end,
      k.created_at desc
    limit  p_limit
    offset v_offset
  )
  select jsonb_agg(to_jsonb(d)) into v_data from docs d;

  return jsonb_build_object(
    'data',  coalesce(v_data, '[]'::jsonb),
    'total', v_total,
    'page',  p_page
  );
end;
$$;

revoke all on function public.admin_list_kyc_documents(int, int, text, uuid) from public;
grant execute on function public.admin_list_kyc_documents(int, int, text, uuid) to authenticated;


-- ── admin_review_kyc_document ─────────────────────────────────────────────────
-- Approve or reject a KYC document.
-- p_action   : 'approve' | 'reject'
-- p_new_tier : optional, upgrade profile kyc_tier on approval ('tier2' | 'tier3')
-- p_reason   : rejection reason (stored in metadata.rejection_reason)

create or replace function public.admin_review_kyc_document(
  p_doc_id   uuid,
  p_action   text,
  p_new_tier text default null,
  p_reason   text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_doc   record;
  v_actor record;
begin
  if not public._is_admin() then
    raise exception 'Accès réservé aux administrateurs';
  end if;

  if p_action not in ('approve', 'reject') then
    raise exception 'Action invalide : approve ou reject attendu';
  end if;

  if p_new_tier is not null and p_new_tier not in ('tier2', 'tier3') then
    raise exception 'Tier KYC invalide';
  end if;

  if p_action = 'reject' and (p_reason is null or trim(p_reason) = '') then
    raise exception 'La raison est obligatoire pour un rejet';
  end if;

  select k.*, p.full_name as user_name
    into v_doc
  from public.kyc_documents k
  join public.profiles p on p.id = k.user_id
  where k.id = p_doc_id;

  if not found then
    raise exception 'Document KYC introuvable';
  end if;

  if coalesce(v_doc.status, 'pending') <> 'pending' then
    raise exception 'Ce document KYC a déjà été traité';
  end if;

  select id, full_name, role into v_actor
  from public.profiles
  where id = auth.uid();

  -- Update the document
  if p_action = 'approve' then
    update public.kyc_documents
       set status      = 'approved',
           reviewed_by = auth.uid(),
           reviewed_at = now(),
           updated_at  = now()
     where id = p_doc_id;

    -- Optionally upgrade kyc_tier
    if p_new_tier is not null then
      update public.profiles
         set kyc_tier   = p_new_tier::public.kyc_tier,
             updated_at = now()
       where id = v_doc.user_id;
    end if;

  else -- reject
    update public.kyc_documents
       set status      = 'rejected',
           reviewed_by = auth.uid(),
           reviewed_at = now(),
           metadata    = metadata || jsonb_build_object('rejection_reason', p_reason),
           updated_at  = now()
     where id = p_doc_id;
  end if;

  -- Audit
  insert into public.audit_logs (action, entity_type, entity_id, actor_id, target_user_id, metadata)
  values (
    'kyc_' || p_action,
    'kyc_document',
    p_doc_id::text,
    auth.uid(),
    v_doc.user_id,
    jsonb_build_object(
      'document_type',  v_doc.document_type,
      'user_name',      v_doc.user_name,
      'actor_name',     v_actor.full_name,
      'reason',         p_reason,
      'new_tier',       p_new_tier
    )
  );

  return jsonb_build_object(
    'success',    true,
    'doc_id',     p_doc_id,
    'action',     p_action,
    'new_tier',   p_new_tier
  );
end;
$$;

revoke all on function public.admin_review_kyc_document(uuid, text, text, text) from public;
grant execute on function public.admin_review_kyc_document(uuid, text, text, text) to authenticated;
