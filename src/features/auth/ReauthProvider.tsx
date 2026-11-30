import { useRef, useState, type FormEvent, type ReactNode } from 'react';
import { LockKeyhole } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { friendlyError } from '../../lib/errors';
import { markActivity } from '../../lib/session';
import { useAuth } from './auth-context';
import { ReauthContext, needsReauth, type ReauthState } from './reauth-context';

/**
 * "Confirme sua senha" para ações sensíveis (PIX, equipe, assinaturas).
 * O banco exige senha confirmada nos últimos 10 minutos; aqui só abrimos a janela e repetimos a ação.
 */
export function ReauthProvider({ children }: { children: ReactNode }) {
  const auth = useAuth();
  const [open, setOpen] = useState(false);
  const [step, setStep] = useState<'password' | 'code'>('password');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const pending = useRef<((ok: boolean) => void) | null>(null);

  function ask() {
    // Com duas etapas ativadas basta o código do app (não derruba a sessão para o nível de senha).
    setStep(auth.hasMfa ? 'code' : 'password');
    setError('');
    setOpen(true);
    return new Promise<boolean>((resolve) => {
      pending.current = resolve;
    });
  }
  function finish(ok: boolean) {
    setOpen(false);
    pending.current?.(ok);
    pending.current = null;
  }

  const run: ReauthState['run'] = async (action) => {
    const first = await action();
    if (!needsReauth(first.error)) return first;
    if (!(await ask())) return first;
    return action();
  };

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    setBusy(true);
    setError('');
    try {
      const client = requireSupabase();
      if (step === 'password') {
        const email = auth.session?.user.email;
        if (!email) throw new Error('Entre novamente na sua conta.');
        const result = await client.auth.signInWithPassword({ email, password: String(form.get('reauth_password')) });
        if (result.error) throw result.error;
        markActivity();
        finish(true);
      } else {
        const factors = await client.auth.mfa.listFactors();
        const factor = factors.data?.totp.find((item) => item.status === 'verified');
        if (!factor) throw new Error('Verificação em duas etapas não encontrada.');
        const verified = await client.auth.mfa.challengeAndVerify({
          factorId: factor.id,
          code: String(form.get('reauth_code')).replace(/\D/g, ''),
        });
        if (verified.error) throw verified.error;
        markActivity();
        finish(true);
      }
    } catch (cause) {
      const text = friendlyError(cause);
      setError(
        /incorretos/i.test(text) ? 'Senha incorreta.' : /invalid|inválid/i.test(text) ? 'Código inválido.' : text,
      );
    } finally {
      setBusy(false);
    }
  }

  return (
    <ReauthContext.Provider value={{ run }}>
      {children}
      {open && (
        <div className="modal-backdrop" role="dialog" aria-modal="true" aria-labelledby="reauth-title">
          <form className="modal-card surface app-form" onSubmit={submit}>
            <LockKeyhole size={26} aria-hidden="true" />
            <h2 id="reauth-title">{step === 'password' ? 'Confirme sua senha' : 'Confirme com o código'}</h2>
            <p className="field-caption">
              {step === 'password'
                ? 'Por segurança, esta alteração pede sua senha. Ela vale pelos próximos 10 minutos.'
                : 'Por segurança, digite o código de 6 dígitos do seu app autenticador. Vale pelos próximos 10 minutos.'}
            </p>
            {step === 'password' ? (
              <label>
                Senha
                <input
                  key="password"
                  name="reauth_password"
                  type="password"
                  autoComplete="current-password"
                  required
                  autoFocus
                />
              </label>
            ) : (
              <label>
                Código
                <input
                  key="code"
                  name="reauth_code"
                  inputMode="numeric"
                  autoComplete="one-time-code"
                  pattern="\d{6}"
                  data-pattern-message="Digite os 6 números do app."
                  maxLength={6}
                  required
                  autoFocus
                />
              </label>
            )}
            {error && (
              <div className="notice error" role="alert">
                {error}
              </div>
            )}
            <div className="row-actions">
              <button className="primary-button" disabled={busy}>
                {busy ? 'Confirmando…' : 'Confirmar'}
              </button>
              <button type="button" className="text-button" onClick={() => finish(false)}>
                Cancelar
              </button>
            </div>
          </form>
        </div>
      )}
    </ReauthContext.Provider>
  );
}
