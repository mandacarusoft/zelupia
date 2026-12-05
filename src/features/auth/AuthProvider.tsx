import { useEffect, useState, type ReactNode } from 'react';
import type { Session } from '@supabase/supabase-js';
import { requireSupabase } from '../../lib/supabase';
import { AuthContext, type Access } from './auth-context';
import { SessionGuard } from './SessionGuard';
import { ACTIVITY_KEY } from '../../lib/session';

export function AuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<Session | null>(null);
  const [loading, setLoading] = useState(true);
  const [access, setAccess] = useState<Access[]>([]);
  const [accessError, setAccessError] = useState('');
  const [recovery, setRecovery] = useState(false);
  const [mfa, setMfa] = useState({ hasMfa: false, pending: false });
  const [revision, setRevision] = useState(0);
  useEffect(() => {
    const client = requireSupabase();
    let currentUser: string | null = null;
    const { data } = client.auth.onAuthStateChange((event, next) => {
      const sameUser = Boolean(next && next.user.id === currentUser);
      currentUser = next?.user.id ?? null;
      setSession(next);
      // Renovação ou nova confirmação de senha da mesma pessoa: atualiza sem esconder a tela.
      if (!sameUser || event === 'SIGNED_OUT') {
        setAccess([]);
        setLoading(Boolean(next));
      }
      // Código das duas etapas aceito: libera na hora (sem esperar a nova consulta de acessos).
      if (event === 'MFA_CHALLENGE_VERIFIED') setMfa({ hasMfa: true, pending: false });
      // Login novo: esta sessão passa a ser a única ativa da conta (os outros aparelhos saem).
      // Fora do callback (setTimeout): chamar o Supabase dentro dele pode travar a troca de sessão.
      // Com duas etapas, a troca de aparelho só vale depois do código (MFA_CHALLENGE_VERIFIED).
      if (next && ((event === 'SIGNED_IN' && !sameUser) || event === 'MFA_CHALLENGE_VERIFIED'))
        window.setTimeout(() => void client.rpc('claim_session'), 0);
      if (event === 'PASSWORD_RECOVERY') setRecovery(true);
      if (event === 'SIGNED_OUT') {
        setRecovery(false);
        setAccessError('');
        setMfa({ hasMfa: false, pending: false });
      }
    });
    return () => data.subscription.unsubscribe();
  }, []);
  useEffect(() => {
    if (!session) return;
    const controller = new AbortController();
    const client = requireSupabase();
    void Promise.all([
      client.rpc('my_access').abortSignal(controller.signal),
      client.auth.mfa.getAuthenticatorAssuranceLevel(),
    ]).then(([{ data, error }, level]) => {
      if (controller.signal.aborted) return;
      const next = level.data?.nextLevel ?? 'aal1';
      const current = level.data?.currentLevel ?? 'aal1';
      setMfa({ hasMfa: next === 'aal2', pending: next === 'aal2' && current !== 'aal2' });
      setAccess(data ?? []);
      setAccessError(error ? 'Não foi possível verificar seus acessos. Tente novamente.' : '');
      setLoading(false);
    });
    return () => controller.abort();
  }, [session, revision]);
  const signOut = async (scope: 'local' | 'global' | 'others' = 'local') => {
    const { error } = await requireSupabase().auth.signOut({ scope });
    if (error) throw error;
    if (scope === 'others') return;
    try {
      window.localStorage.removeItem(ACTIVITY_KEY);
    } catch {
      // armazenamento indisponível
    }
    setAccess([]);
    setSession(null);
    setRecovery(false);
  };
  return (
    <AuthContext.Provider
      value={{
        session,
        access,
        loading,
        accessError,
        recovery,
        hasMfa: mfa.hasMfa,
        mfaPending: mfa.pending,
        refreshAccess: () => setRevision((value) => value + 1),
        signOut,
      }}
    >
      {children}
      <SessionGuard />
    </AuthContext.Provider>
  );
}
