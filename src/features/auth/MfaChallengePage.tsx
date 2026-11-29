import { useEffect, useState, type FormEvent } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import { ShieldCheck } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { friendlyError } from '../../lib/errors';
import { markActivity } from '../../lib/session';
import { useAuth } from './auth-context';

/** Segunda etapa do login: código do app autenticador. */
export function MfaChallengePage() {
  const auth = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [verified, setVerified] = useState(false);
  const back = new URLSearchParams(location.search).get('voltar');
  const destination = back?.startsWith('/') && !back.startsWith('//') ? back : '/perfil';
  useEffect(() => {
    if (verified && !auth.mfaPending && !auth.loading) navigate(destination, { replace: true });
  }, [verified, auth.mfaPending, auth.loading, destination, navigate]);
  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const code = String(new FormData(event.currentTarget).get('code')).replace(/\D/g, '');
    setBusy(true);
    setError('');
    try {
      const mfa = requireSupabase().auth.mfa;
      const factors = await mfa.listFactors();
      const factor = factors.data?.totp.find((item) => item.status === 'verified');
      if (!factor) throw new Error('Verificação em duas etapas não encontrada.');
      const result = await mfa.challengeAndVerify({ factorId: factor.id, code });
      if (result.error) throw result.error;
      markActivity();
      auth.refreshAccess();
      // Só segue quando o app já registrou a verificação; senão a próxima página pediria o código de novo.
      setVerified(true);
    } catch (cause) {
      const text = friendlyError(cause);
      setError(/invalid|inválid/i.test(text) ? 'Código inválido. Confira o app e tente de novo.' : text);
    } finally {
      setBusy(false);
    }
  }
  return (
    <section className="onboarding-page surface">
      <span className="future-icon">
        <ShieldCheck size={32} />
      </span>
      <span className="eyebrow">VERIFICAÇÃO EM DUAS ETAPAS</span>
      <h1>Falta só o código.</h1>
      <p>Abra o seu app autenticador e digite o código de 6 números da Zelupia.</p>
      <form className="app-form" onSubmit={submit}>
        <label>
          Código
          <input
            name="code"
            inputMode="numeric"
            autoComplete="one-time-code"
            pattern="\d{6}"
            data-pattern-message="Digite os 6 números do app."
            maxLength={6}
            required
            autoFocus
          />
        </label>
        {error && (
          <div className="notice error" role="alert">
            {error}
          </div>
        )}
        <button className="primary-button" disabled={busy || verified}>
          {busy || verified ? 'Verificando…' : 'Verificar e entrar'}
        </button>
        <button
          type="button"
          className="text-button"
          onClick={() => void auth.signOut('local').then(() => navigate('/entrar', { replace: true }))}
        >
          Sair e entrar com outra conta
        </button>
      </form>
    </section>
  );
}
