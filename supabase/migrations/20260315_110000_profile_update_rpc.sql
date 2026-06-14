-- Migration: user can update their own profile (name only for now)

create or replace function public.update_own_profile(
  p_full_name text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Session invalide';
  end if;

  p_full_name := trim(p_full_name);
  if length(p_full_name) < 2 then
    raise exception 'Le nom doit contenir au moins 2 caractères';
  end if;
  if length(p_full_name) > 100 then
    raise exception 'Le nom est trop long (100 caractères max)';
  end if;

  update public.profiles
     set full_name  = p_full_name,
         updated_at = now()
   where id = v_user_id;

  return jsonb_build_object('success', true, 'full_name', p_full_name);
end;
$$;

revoke all on function public.update_own_profile(text) from public;
grant execute on function public.update_own_profile(text) to authenticated;

-- User can request their own account deletion (soft-flag for admin to process)
-- Hard delete is done by admin via Supabase dashboard / service role
create or replace function public.request_account_deletion(
  p_reason text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Session invalide';
  end if;

  -- Mark the account as closed / deletion requested
  update public.profiles
     set status     = 'closed',
         updated_at = now()
   where id = v_user_id;

  -- Audit trail
  insert into public.audit_logs(action, entity_type, entity_id, actor_id, metadata)
  values (
    'account_deletion_requested',
    'profile',
    v_user_id::text,
    v_user_id,
    jsonb_build_object('reason', p_reason)
  );

  return jsonb_build_object('success', true);
end;
$$;

revoke all on function public.request_account_deletion(text) from public;
grant execute on function public.request_account_deletion(text) to authenticated;
