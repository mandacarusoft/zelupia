import { createClient } from '@supabase/supabase-js';
import type { Database } from '../types/database';
import { endSessionIfBrowserWasClosed } from './session';

const envUrl = import.meta.env.VITE_SUPABASE_URL as string | undefined;
// Em desenvolvimento, o Supabase local passa pelo proxy do Vite (/supabase). Assim o app
// também funciona no celular ou por túnel (VS Code, devtunnels), onde 127.0.0.1 seria o
// próprio aparelho e não o computador.
const isLocalSupabase = Boolean(envUrl && /^https?:\/\/(127\.0\.0\.1|localhost)(:\d+)?/.test(envUrl));
const url =
  import.meta.env.DEV && isLocalSupabase && typeof window !== 'undefined'
    ? `${window.location.origin}/supabase`
    : envUrl;
const key = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY as string | undefined;
// Sem fallback para dados em memória: falha de conexão aparece na interface.
// Fechou o navegador? A sessão salva é apagada antes de o cliente do Supabase iniciar.
if (typeof window !== 'undefined') endSessionIfBrowserWasClosed();
export const supabase =
  url && key
    ? createClient<Database>(url, key, {
        auth: { persistSession: true, autoRefreshToken: true },
      })
    : null;
export function requireSupabase() {
  if (!supabase) throw new Error('Configure o Supabase local em .env.local e reinicie o Vite.');
  return supabase;
}
