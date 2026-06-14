create or replace function public._enforce_limits(
  p_actor_id uuid,
  p_kyc_tier public.kyc_tier,
  p_total_amount numeric
) returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public._enforce_limits(
    p_actor_id,
    p_kyc_tier::text,
    p_total_amount
  );
end;
$$;

grant execute on function public._enforce_limits(uuid, public.kyc_tier, numeric)
  to authenticated;
