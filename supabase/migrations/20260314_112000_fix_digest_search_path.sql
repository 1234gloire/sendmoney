create or replace function public.digest(
  p_data text,
  p_algorithm text
) returns bytea
language sql
immutable
security definer
set search_path = public
as $$
  select extensions.digest(p_data, p_algorithm);
$$;

grant execute on function public.digest(text, text) to authenticated;
