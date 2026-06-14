// Helpers Supabase partagés pour les Edge Functions.
import { createClient, SupabaseClient } from "jsr:@supabase/supabase-js@2";

// Client agissant AU NOM de l'utilisateur (respecte RLS + auth.uid()).
// Utilisé pour les RPC sécurisées par auth.uid() = sender_id.
export function userClient(req: Request): SupabaseClient {
  const authHeader = req.headers.get("Authorization") ?? "";
  return createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    { global: { headers: { Authorization: authHeader } } },
  );
}

// Client service_role (bypass RLS) — pour le webhook et les helpers internes.
export function serviceClient(): SupabaseClient {
  return createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );
}

export function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}
