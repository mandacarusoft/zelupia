import { useState, type FormEvent } from 'react';
import { useNavigate } from 'react-router-dom';
import { KeyRound } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { friendlyError } from '../../lib/errors';
import { LEGAL_VERSION } from '../../lib/legal';
import { TermsConsent } from '../legal/ConsentFields';
import { useAuth } from './auth-context';
import { PASSWORD_MESSAGE, PASSWORD_PATTERN } from '../../lib/password';

/**
 * Primeiro acesso de quem recebeu uma senha provisória do dono do espaço:
 * cria a própria senha e aceita os termos antes de usar o painel.
 */
export function FirstAccessPage() {
  const auth = useAuth();
  const navigate = useNavigate();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const name = String(auth.session?.user.user_metadata.display_name ?? '').split(' ')[0];
  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    const password = String(form.get('password'));
    if (password !== String(form.get('confirm'))) {
      setError('As senhas precisam ser iguais.');
      return;
    }
    setBusy(true);
    setError('');
    try {
      const client = requireSupabase();
      const updated = await client.auth.updateUser({ password, data: { must_change_password: false } });
      if (updated.error) throw updated.error;
      const accepted = await client.rpc('accept_legal_terms', { p_version: LEGAL_VERSION });
      if (accepted.error) throw accepted.error;
      // A senha provisória pode ter sido usada em outro aparelho: encerra as outras sessões.
      await auth.signOut('others').catch(() => undefined);
      auth.refreshAccess();
      navigate('/painel', { replace: true });
    } catch (cause) {
      const text = friendlyError(cause);
      setError(
        /different|diferente/i.test(text)
          ? 'A nova senha precisa ser diferente da senha provisória.'
          : /reauth|recent/i.test(text)
            ? 'Por segurança, saia e entre de novo com a senha provisória para concluir.'
            : text,
      );
    } finally {
      setBusy(false);
    }
  }
  return (
    <section className="onboarding-page surface">
      <span className="future-icon">
        <KeyRound size={32} />
      </span>
      <span className="eyebrow">PRIMEIRO ACESSO</span>
      <h1>{name ? `Bem-vindo, ${name}.` : 'Bem-vindo à equipe.'}</h1>
      <p>
        Você entrou com uma senha provisória criada pelo dono do espaço. Crie agora a sua senha: só você vai saber qual
        é.
      </p>
      <form className="app-form" onSubmit={submit}>
        <label>
          Nova senha
          <input
            name="password"
            type="password"
            autoComplete="new-password"
            required
            minLength={10}
            maxLength={72}
            pattern={PASSWORD_PATTERN}
            data-pattern-message={PASSWORD_MESSAGE}
            placeholder="10+ caracteres, com A-Z, a-z e número"
          />
        </label>
        <label>
          Repita a nova senha
          <input
            name="confirm"
            type="password"
            autoComplete="new-password"
            required
            minLength={10}
            maxLength={72}
            data-match="password"
          />
        </label>
        <div className="consent-box">
          <TermsConsent />
        </div>
        {error && (
          <div className="notice error" role="alert">
            {error}
          </div>
        )}
        <button className="primary-button" disabled={busy}>
          {busy ? 'Salvando…' : 'Salvar e entrar'}
        </button>
      </form>
    </section>
  );
}
