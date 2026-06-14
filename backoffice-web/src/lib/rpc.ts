import { supabase } from "./supabase";

export async function callRpc<T>(
  functionName: string,
  params?: Record<string, unknown>,
): Promise<T> {
  const { data, error } = await supabase.rpc(functionName, params ?? {});

  if (error) {
    throw new Error(extractSupabaseError(error.message));
  }

  return data as T;
}

function extractSupabaseError(message: string) {
  const index = message.indexOf(": ");
  return index >= 0 ? message.slice(index + 2) : message;
}
