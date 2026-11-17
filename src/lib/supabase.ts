import { createClient } from '@supabase/supabase-js';
import type { Database } from '../types/database';

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const key = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY as string | undefined;
// Sem fallback para dados em memória: falha de conexão aparece na interface.
export const supabase = url && key ? createClient<Database>(url, key) : null;
export function requireSupabase() {
  if (!supabase) throw new Error('Configure o Supabase local em .env.local e reinicie o Vite.');
  return supabase;
}
