import { createContext, useContext } from 'react';

type Result<T> = { data: T; error: { message: string } | null };
export type ReauthState = {
  /** Executa a ação; se o banco pedir a senha de novo, abre a confirmação e tenta outra vez. */
  run: <T>(action: () => PromiseLike<Result<T>>) => Promise<Result<T>>;
};
export const ReauthContext = createContext<ReauthState | null>(null);
export function useReauth() {
  const value = useContext(ReauthContext);
  if (!value) throw new Error('ReauthProvider não encontrado.');
  return value;
}
export function needsReauth(error: { message?: string } | null | undefined) {
  return Boolean(error?.message && /REAUTH_REQUIRED/.test(error.message));
}
