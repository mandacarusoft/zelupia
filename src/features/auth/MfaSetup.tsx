import { useEffect, useState, type FormEvent } from 'react';
import { ShieldCheck, Smartphone } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { friendlyError } from '../../lib/errors';
import { useAuth } from './auth-context';

type Enrolling = { id: string; qr: string; secret: string };

/** Ativar/desativar a verificação em duas etapas (app autenticador: Google Authenticator, Authy etc.). */
export function MfaSetup({ onDone, required = false }: { onDone?: () => void; required?: boolean }) {
  const auth = useAuth();
  const [verifiedId, setVerifiedId] = useState<string | null>(null);
  const [loaded, setLoaded] = useState(false);
  const [enrolling, setEnrolling] = useState<Enrolling | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const [revision, setRevision] = useState(0);

  useEffect(() => {
    let alive = true;
    void requireSupabase()
      .auth.mfa.listFactors()
      .then(({ data }) => {
        if (!alive) return;
        const verified = data?.all.find((factor) => factor.factor_type === 'totp' && factor.status === 'verified');
        setVerifiedId(verified?.id ?? null);
        setLoaded(true);
      });
    return () => {
      alive = false;
    };
  }, [revision, auth.session?.user.id]);

  async function start() {
    if (busy) return;
    setBusy(true);
    setError('');
    setMessage('');
    try {
      const mfa = requireSupabase().auth.mfa;
      // Tentativas anteriores não concluídas ocupam o limite de fatores: remove antes.
      const current = await mfa.listFactors();
      for (const factor of current.data?.all ?? [])
        if (factor.status !== 'verified') await mfa.unenroll({ factorId: factor.id });
      const result = await mfa.enroll({ factorType: 'totp', friendlyName: `Zelupia ${Date.now()}` });
      if (result.error) throw result.error;
      setEnrolling({ id: result.data.id, qr: result.data.totp.qr_code, secret: result.data.totp.secret });
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  async function confirm(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!enrolling || busy) return;
    const code = String(new FormData(event.currentTarget).get('mfa_code')).replace(/\D/g, '');
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().auth.mfa.challengeAndVerify({ factorId: enrolling.id, code });
      if (result.error) throw result.error;
      setEnrolling(null);
      setMessage('Verificação em duas etapas ativada. Nos próximos logins, o app vai pedir o código.');
      setRevision((value) => value + 1);
      auth.refreshAccess();
      onDone?.();
    } catch (cause) {
      const text = friendlyError(cause);
      setError(/invalid|inválid/i.test(text) ? 'Código inválido. Confira o horário do celular e tente de novo.' : text);
    } finally {
      setBusy(false);
    }
  }
  async function disable() {
    if (!verifiedId || busy) return;
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().auth.mfa.unenroll({ factorId: verifiedId });
      if (result.error) throw result.error;
      await requireSupabase().auth.refreshSession();
      setMessage('Verificação em duas etapas desativada.');
      setRevision((value) => value + 1);
      auth.refreshAccess();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }

  if (!loaded) return null;
  return (
    <div className="mfa-setup">
      <h3>
        <ShieldCheck size={18} /> Verificação em duas etapas
      </h3>
      {verifiedId ? (
        <>
          <p className="field-caption">
            <strong className="mfa-on">Ativada.</strong> Ao entrar, além da senha, o app pede o código do seu celular.
          </p>
          {!required && (
            <button type="button" className="text-button danger-text" disabled={busy} onClick={() => void disable()}>
              Desativar
            </button>
          )}
        </>
      ) : enrolling ? (
        <form className="app-form" onSubmit={confirm}>
          <ol className="mfa-steps">
            <li>Abra um app autenticador (Google Authenticator, Microsoft Authenticator, Authy…).</li>
            <li>Leia o QR Code abaixo ou digite a chave.</li>
            <li>Digite o código de 6 números que aparecer no app.</li>
          </ol>
          <img
            className="mfa-qr"
            src={enrolling.qr}
            alt="QR Code da verificação em duas etapas"
            width={180}
            height={180}
          />
          <code className="mfa-secret">{enrolling.secret}</code>
          <label>
            Código do app
            <input
              name="mfa_code"
              inputMode="numeric"
              autoComplete="one-time-code"
              pattern="\d{6}"
              data-pattern-message="Digite os 6 números do app."
              maxLength={6}
              required
              autoFocus
            />
          </label>
          <div className="row-actions">
            <button className="primary-button" disabled={busy}>
              {busy ? 'Confirmando…' : 'Confirmar e ativar'}
            </button>
            <button type="button" className="text-button" onClick={() => setEnrolling(null)}>
              Cancelar
            </button>
          </div>
        </form>
      ) : (
        <>
          <p className="field-caption">
            {required
              ? 'A administração da Zelupia exige a verificação em duas etapas. Ative para continuar.'
              : 'Proteção extra: mesmo que alguém descubra sua senha, não entra sem o código do seu celular.'}
          </p>
          <button type="button" className="secondary-button" disabled={busy} onClick={() => void start()}>
            <Smartphone size={16} /> {busy ? 'Preparando…' : 'Ativar com app autenticador'}
          </button>
        </>
      )}
      {error && (
        <div className="notice error" role="alert">
          {error}
        </div>
      )}
      {message && (
        <div className="notice success" role="status">
          {message}
        </div>
      )}
    </div>
  );
}
