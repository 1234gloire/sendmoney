-- Suppression de compte (soft-delete) pour l'app remittance.
-- Ajoute la valeur 'closed' à l'enum account_status et (re)crée la RPC
-- request_account_deletion en version défensive (audit best-effort).
-- Appliqué d'abord à la main en prod (15/06) ; cette migration trace le changement.

-- 1) Valeur d'enum 'closed' (compte fermé à la demande de l'utilisateur)
alter type account_status add value if not exists 'closed';

-- 2) RPC de demande de suppression — passe le profil en 'closed'.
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

  update public.profiles
     set status     = 'closed',
         updated_at = now()
   where id = v_user_id;

  -- Audit best-effort : ne fait pas échouer la suppression si la table diffère.
  begin
    insert into public.audit_logs(action, entity_type, entity_id, actor_id, metadata)
    values (
      'account_deletion_requested', 'profile',
      v_user_id::text, v_user_id,
      jsonb_build_object('reason', p_reason)
    );
  exception when others then
    null;
  end;

  return jsonb_build_object('success', true);
end;
$$;

revoke all on function public.request_account_deletion(text) from public;
grant execute on function public.request_account_deletion(text) to authenticated;
