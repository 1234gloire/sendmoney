-- Fix PGRST203: drop old admin_list_merchants overloads, keep only the 5-param version

drop function if exists public.admin_list_merchants(integer, integer, boolean, text);
drop function if exists public.admin_list_merchants(integer, integer, text, boolean);
