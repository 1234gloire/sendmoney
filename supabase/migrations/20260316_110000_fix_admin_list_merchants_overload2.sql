-- Fix PGRST203: drop toutes les versions de admin_list_merchants sauf la 5-params officielle
-- Les signatures qui causent l'ambiguïté :
--   (integer, integer, text, boolean)          ← à dropper
--   (integer, integer, text, text, boolean)    ← à garder

drop function if exists public.admin_list_merchants(integer, integer, text, boolean);
drop function if exists public.admin_list_merchants(integer, integer, boolean, text);
drop function if exists public.admin_list_merchants(integer, integer, text);
drop function if exists public.admin_list_merchants(integer, integer);
