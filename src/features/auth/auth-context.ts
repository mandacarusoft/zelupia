import { createContext, useContext } from 'react';
import type { Session } from '@supabase/supabase-js';

export type Access = { is_admin: boolean; establishment_id: string | null; permission: string | null };
export type AuthState = {
  session: Session | null;
  loading: boolean;
  access: Access[];
  accessError: string;
  recovery: boolean;
  /** Conta com verificação em duas etapas ativada. */
  hasMfa: boolean;
  /** Entrou só com a senha e ainda falta o código das duas etapas. */
  mfaPending: boolean;
  refreshAccess: () => void;
  /** scope 'global' desconecta todos os aparelhos; 'others' todos menos este. */
  signOut: (scope?: 'local' | 'global' | 'others') => Promise<void>;
};
export const AuthContext = createContext<AuthState | null>(null);
export function useAuth() {
  const value = useContext(AuthContext);
  if (!value) throw new Error('AuthProvider não encontrado.');
  return value;
}
