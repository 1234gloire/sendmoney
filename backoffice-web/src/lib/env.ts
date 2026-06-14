const fallbackSupabaseUrl = "https://onelqfgxcidsxzufglrj.supabase.co";
const fallbackSupabaseAnonKey =
  "sb_publishable_qStxHqSYXcM9f2K6WaQ00g_ozROBkFe";

const supabaseUrl =
  (import.meta.env.VITE_SUPABASE_URL as string | undefined) ||
  (import.meta.env.SUPABASE_URL as string | undefined) ||
  fallbackSupabaseUrl;

const supabaseAnonKey =
  (import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined) ||
  (import.meta.env.SUPABASE_ANON_KEY as string | undefined) ||
  fallbackSupabaseAnonKey;

export const env = {
  supabaseUrl,
  supabaseAnonKey,
};
