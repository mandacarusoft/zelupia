import { useEffect, useState, type ReactNode } from 'react';
import type { Session } from '@supabase/supabase-js';
import { requireSupabase } from '../../lib/supabase';
import { AuthContext, type Access } from './auth-context';

export function AuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<Session | null>(null);
  const [loading, setLoading] = useState(true);
  const [access, setAccess] = useState<Access[]>([]);
  const [accessError, setAccessError] = useState('');
  const [recovery, setRecovery] = useState(false);
  const [revision, setRevision] = useState(0);
  useEffect(() => {
    const client = requireSupabase();
    const { data } = client.auth.onAuthStateChange((event, next) => {
      setSession(next);
      setAccess([]);
      setLoading(Boolean(next));
      if (event === 'PASSWORD_RECOVERY') setRecovery(true);
      if (event === 'SIGNED_OUT') {
        setRecovery(false);
        setAccessError('');
      }
    });
    return () => data.subscription.unsubscribe();
  }, []);
  useEffect(() => {
    if (!session) return;
    const controller = new AbortController();
    void requireSupabase()
      .rpc('my_access')
      .abortSignal(controller.signal)
      .then(({ data, error }) => {
        if (controller.signal.aborted) return;
        setAccess(data ?? []);
        setAccessError(error ? 'Não foi possível verificar seus acessos. Tente novamente.' : '');
        setLoading(false);
      });
    return () => controller.abort();
  }, [session, revision]);
  const signOut = async () => {
    const { error } = await requireSupabase().auth.signOut({ scope: 'local' });
    if (error) throw error;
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
        refreshAccess: () => setRevision((value) => value + 1),
        signOut,
      }}
    >
      {children}
    </AuthContext.Provider>
  );
}
