/**
 * Regras de sessão do app.
 * - A sessão termina ao fechar o navegador (ver endSessionIfBrowserWasClosed).
 * - Inatividade: o app sai sozinho depois de um tempo parado (varia por perfil).
 */
export const ACTIVITY_KEY = 'zelupia:last-activity';

export const IDLE_LIMITS = {
  customer: 30 * 60_000,
  team: 2 * 60 * 60_000,
  admin: 30 * 60_000,
} as const;
export const IDLE_WARNING_MS = 60_000;

export type IdleRole = keyof typeof IDLE_LIMITS;

export function idleRole(access: { is_admin: boolean; permission: string | null }[]): IdleRole {
  if (access.some((item) => item.is_admin)) return 'admin';
  if (access.some((item) => item.permission === 'owner' || item.permission === 'staff')) return 'team';
  return 'customer';
}

function safe<T>(action: () => T, fallback: T): T {
  try {
    return action();
  } catch {
    return fallback;
  }
}

const HEARTBEAT_KEY = 'zelupia:tab-alive';
/** Sem nenhuma aba aberta por mais que isso, consideramos que o navegador foi fechado. */
const CLOSED_AFTER_MS = 20_000;

/**
 * A sessão termina ao fechar o navegador: cada aba aberta avisa a cada 5 s que está viva.
 * Ao abrir o app, se ninguém avisou há mais de 20 s (navegador fechado), a sessão salva é apagada
 * antes de o Supabase lê-la. Recarregar a página ou abrir outra aba mantém a sessão.
 */
export function endSessionIfBrowserWasClosed() {
  safe(() => {
    const last = Number(window.localStorage.getItem(HEARTBEAT_KEY) ?? 0);
    if (Date.now() - last > CLOSED_AFTER_MS) {
      for (const key of Object.keys(window.localStorage))
        if (key.startsWith('sb-') && key.includes('auth-token')) window.localStorage.removeItem(key);
      window.localStorage.removeItem(ACTIVITY_KEY);
    }
    const beat = () => window.localStorage.setItem(HEARTBEAT_KEY, String(Date.now()));
    beat();
    window.setInterval(beat, 5_000);
  }, undefined);
}

export function markActivity(now = Date.now()) {
  safe(() => window.localStorage.setItem(ACTIVITY_KEY, String(now)), undefined);
}
export function lastActivity(): number | null {
  const value = safe(() => window.localStorage.getItem(ACTIVITY_KEY), null);
  return value ? Number(value) || null : null;
}

/** Quanto falta (ms) para sair por inatividade; negativo = já passou. */
export function idleRemaining(last: number | null, role: IdleRole, now = Date.now()) {
  if (!last) return IDLE_LIMITS[role];
  return IDLE_LIMITS[role] - (now - last);
}
