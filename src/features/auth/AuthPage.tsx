import { useState, type FormEvent } from 'react';
import { Link, Navigate, useLocation, useNavigate } from 'react-router-dom';
import { ArrowRight, Eye, EyeOff, ShieldCheck, Sparkles } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { friendlyError } from '../../lib/errors';
import { useAuth } from './auth-context';
import { LEGAL_VERSION } from '../../lib/legal';
import { TermsConsent } from '../legal/ConsentFields';
import { SparkMark } from '../../components/SparkMark';
import { markActivity } from '../../lib/session';
import { PASSWORD_PATTERN, PASSWORD_MESSAGE } from '../../lib/password';

/** Avisos na tela de entrada conforme o motivo da saída (?motivo=...). */
const SIGN_OUT_REASONS: Record<string, string> = {
  inatividade: 'Por segurança, sua sessão foi encerrada por falta de uso. Entre de novo para continuar.',
  'outro-aparelho':
    'Sua conta foi acessada em outro aparelho, por isso você foi desconectado aqui. Se não foi você, entre e troque sua senha.',
  desconectado: 'Você foi desconectado de todos os aparelhos. Entre de novo para continuar.',
};

export function AuthPage({ mode }: { mode: 'login' | 'signup' | 'forgot' | 'reset' }) {
  const auth = useAuth();
  const location = useLocation();
  const navigate = useNavigate();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const from = new URLSearchParams(location.search).get('voltar');
  const destination = from?.startsWith('/') && !from.startsWith('//') ? from : '/perfil';
  if (auth.session && !auth.loading && mode === 'login' && !auth.recovery) return <Navigate to={destination} replace />;
  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    const email = String(form.get('email') ?? '').trim();
    const password = String(form.get('password') ?? '');
    setBusy(true);
    setError('');
    setSuccess('');
    try {
      const client = requireSupabase();
      if (mode === 'signup') {
        if (password !== form.get('confirm')) throw new Error('As senhas precisam ser iguais.');
        if (!form.get('accept_terms'))
          throw new Error('Aceite os Termos de Uso e a Política de Privacidade para continuar.');
        const displayName = String(form.get('name')).trim();
        const phone = String(form.get('phone') ?? '').trim();
        // O perfil é criado no banco pelo trigger on_auth_user_created a partir destes metadados,
        // inclusive quando a confirmação de e-mail está ativa e o signUp não devolve sessão.
        markActivity();
        const { data, error: signupError } = await client.auth.signUp({
          email,
          password,
          options: {
            // terms_version: o trigger registra o aceite dos termos como prova do consentimento.
            data: { display_name: displayName, phone: phone || null, terms_version: LEGAL_VERSION },
            emailRedirectTo: `${window.location.origin}/perfil`,
          },
        });
        if (signupError) throw signupError;
        if (data.session) navigate(destination, { replace: true });
        else setSuccess('Conta criada. Confira seu e-mail para confirmar o acesso.');
      } else if (mode === 'login') {
        markActivity();
        const result = await client.auth.signInWithPassword({ email, password });
        if (result.error) throw result.error;
        // Duas etapas ativadas: pede o código antes de seguir.
        const level = await client.auth.mfa.getAuthenticatorAssuranceLevel();
        if (level.data?.nextLevel === 'aal2' && level.data.currentLevel !== 'aal2')
          navigate(`/verificacao?voltar=${encodeURIComponent(destination)}`, { replace: true });
        else navigate(destination, { replace: true });
      } else if (mode === 'forgot') {
        const result = await client.auth.resetPasswordForEmail(email, {
          redirectTo: `${window.location.origin}/redefinir-senha`,
        });
        if (result.error) throw result.error;
        setSuccess(
          'Se houver uma conta com esse e-mail, você receberá as instruções de recuperação. No ambiente local, confira a caixa de e-mails de teste.',
        );
      } else {
        if (password !== form.get('confirm')) throw new Error('As senhas precisam ser iguais.');
        const result = await client.auth.updateUser({ password });
        if (result.error) throw result.error;
        // Senha nova: encerra a sessão em todos os aparelhos.
        await auth.signOut('global');
        setSuccess('Senha atualizada. Entre novamente com a nova senha.');
      }
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  const titles = {
    login: 'Bom ter você de volta.',
    signup: 'Seu cuidado começa com você.',
    forgot: 'Vamos recuperar seu acesso.',
    reset: 'Uma nova senha para sua conta.',
  };
  return (
    <div className="auth-layout">
      <aside className="auth-story">
        <span className="eyebrow">MAIS TEMPO PARA VOCÊ</span>
        <h2>
          Seu próximo
          <br />
          bom momento
          <br />
          começa aqui<span>.</span>
        </h2>
        <p>Encontre profissionais, descubra novos espaços e organize seus cuidados em um só lugar.</p>
        <div className="auth-story-note">
          <Sparkles size={25} />
          <span>
            Pequenos cuidados.
            <br />
            <strong>Grandes sorrisos.</strong>
          </span>
        </div>
        <span className="auth-flower" aria-hidden="true">
          <SparkMark />
        </span>
      </aside>
      <section className="auth-form-panel">
        <span className="eyebrow">SUA CONTA ZELUPIA</span>
        <h1>{titles[mode]}</h1>
        <p>
          {mode === 'signup'
            ? 'Crie sua conta para contratar serviços. Você também poderá cadastrar e gerenciar seu espaço.'
            : 'Tudo pronto para cuidar do seu próximo momento.'}
        </p>
        {!error && mode === 'login' && SIGN_OUT_REASONS[new URLSearchParams(location.search).get('motivo') ?? ''] && (
          <div className="notice" role="status">
            {SIGN_OUT_REASONS[new URLSearchParams(location.search).get('motivo') ?? '']}
          </div>
        )}
        {error && (
          <div className="notice error" role="alert">
            {error}
          </div>
        )}
        {success && (
          <div className="notice success" role="status">
            {success}
          </div>
        )}
        {mode === 'reset' && !auth.session && !success ? (
          <div className="notice">
            Abra o link recebido no e-mail de recuperação.<Link to="/recuperar-acesso"> Solicitar novo link</Link>
          </div>
        ) : (
          !success && (
            <form className="app-form" onSubmit={submit}>
              {mode === 'signup' && (
                <>
                  <label>
                    Seu nome
                    <input
                      name="name"
                      autoComplete="name"
                      minLength={2}
                      maxLength={120}
                      required
                      placeholder="Como você prefere ser chamado?"
                    />
                  </label>
                  <label>
                    Telefone <small>(opcional)</small>
                    <input
                      name="phone"
                      type="tel"
                      data-validate="phone"
                      data-mask="phone"
                      inputMode="numeric"
                      autoComplete="tel"
                      minLength={8}
                      maxLength={30}
                      placeholder="(88) 99999-9999"
                    />
                  </label>
                </>
              )}
              {mode !== 'reset' && (
                <label>
                  E-mail
                  <input
                    name="email"
                    type="email"
                    data-mask="email"
                    autoComplete="email"
                    maxLength={254}
                    required
                    placeholder="voce@exemplo.com"
                  />
                </label>
              )}
              {mode !== 'forgot' && (
                <>
                  <label>
                    Senha
                    <span className="password-field">
                      <input
                        name="password"
                        type={showPassword ? 'text' : 'password'}
                        autoComplete={mode === 'login' ? 'current-password' : 'new-password'}
                        minLength={mode === 'login' ? 1 : 10}
                        pattern={mode === 'login' ? undefined : PASSWORD_PATTERN}
                        data-pattern-message={PASSWORD_MESSAGE}
                        maxLength={128}
                        required
                        placeholder={mode === 'login' ? 'Sua senha' : '10+ caracteres, com A-Z, a-z e número'}
                      />
                      <button
                        type="button"
                        aria-label={showPassword ? 'Ocultar senha' : 'Mostrar senha'}
                        onClick={() => setShowPassword(!showPassword)}
                      >
                        {showPassword ? <EyeOff size={17} /> : <Eye size={17} />}
                      </button>
                    </span>
                  </label>
                  {mode !== 'login' && (
                    <label>
                      Confirmar senha
                      <input
                        name="confirm"
                        type="password"
                        data-match="password"
                        autoComplete="new-password"
                        minLength={10}
                        maxLength={128}
                        required
                        placeholder="Repita a senha"
                      />
                    </label>
                  )}
                </>
              )}
              {mode === 'signup' && (
                <div className="consent-box">
                  <TermsConsent />
                </div>
              )}
              {mode === 'login' && (
                <Link className="form-link" to="/recuperar-acesso">
                  Esqueci minha senha
                </Link>
              )}
              <button className="primary-button" disabled={busy}>
                {busy
                  ? 'Aguarde…'
                  : mode === 'signup'
                    ? 'Criar minha conta'
                    : mode === 'forgot'
                      ? 'Enviar instruções'
                      : mode === 'reset'
                        ? 'Salvar nova senha'
                        : 'Entrar na minha conta'}
                <ArrowRight size={17} />
              </button>
            </form>
          )
        )}
        <p className="auth-switch">
          {mode === 'login' ? (
            <>
              Ainda não tem uma conta? <Link to={`/cadastro${location.search}`}>Cadastre-se</Link>
            </>
          ) : (
            <Link to={`/entrar${location.search}`}>Voltar para entrar</Link>
          )}
        </p>
        <div className="auth-security">
          <ShieldCheck size={16} /> Seus dados protegidos. Seu cuidado em primeiro lugar.
        </div>
      </section>
    </div>
  );
}
