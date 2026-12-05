import { useState, type FormEvent } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { ArrowRight, Building2, CalendarDays, LayoutDashboard, LogOut, ShieldCheck } from 'lucide-react';
import { useAuth } from '../auth/auth-context';
import { useRemote } from '../../lib/useRemote';
import { requireSupabase } from '../../lib/supabase';
import { friendlyError } from '../../lib/errors';
import { RemoteState } from '../../components/RemoteState';
import { formatPhone } from '../../lib/masks';
import { useTrialOffer } from '../billing/useSpaceBilling';
import { ProfileAvatar } from './ProfileAvatar';
import { MfaSetup } from '../auth/MfaSetup';

export function ProfilePage() {
  const auth = useAuth();
  const trial = useTrialOffer();
  const navigate = useNavigate();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');
  const profile = useRemote(`profile:${auth.session?.user.id}`, async (signal) => {
    const result = await requireSupabase()
      .from('profiles')
      .select('id,display_name,phone,created_at,avatar_path')
      .eq('id', auth.session!.user.id)
      .abortSignal(signal)
      .maybeSingle();
    if (result.error) throw result.error;
    return result.data;
  });
  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    setBusy(true);
    setError('');
    setSuccess('');
    try {
      const fields = { display_name: String(form.get('name')).trim(), phone: String(form.get('phone')).trim() || null };
      const result = profile.data
        ? await requireSupabase().from('profiles').update(fields).eq('id', auth.session!.user.id)
        : await requireSupabase()
            .from('profiles')
            .insert({ id: auth.session!.user.id, ...fields });
      if (result.error) throw result.error;
      setSuccess('Seu perfil foi atualizado.');
      profile.reload();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  const [confirmAll, setConfirmAll] = useState(false);
  async function signOutEverywhere() {
    try {
      // Primeiro invalida a sessão ativa (os outros aparelhos e abas saem em segundos),
      // depois cancela a renovação de todas as sessões no servidor de login.
      const ended = await requireSupabase().rpc('end_all_sessions');
      if (ended.error) throw ended.error;
      await auth.signOut('global');
      navigate('/entrar?motivo=desconectado');
    } catch (cause) {
      setError(friendlyError(cause));
    }
  }
  async function signOut() {
    try {
      await auth.signOut();
      navigate('/');
    } catch (cause) {
      setError(friendlyError(cause));
    }
  }
  return (
    <section className="account-page">
      <div className="account-heading">
        <ProfileAvatar
          userId={auth.session!.user.id}
          path={profile.data?.avatar_path ?? null}
          name={profile.data?.display_name ?? ''}
          changed={profile.reload}
        />
        <div>
          <span className="eyebrow">SEU ESPAÇO NA ZELUPIA</span>
          <h1>
            Olá, {profile.data?.display_name.split(' ')[0] ?? 'você'}
            <span>.</span>
          </h1>
          <p>Seu perfil, seus cuidados e suas próximas experiências.</p>
        </div>
      </div>
      <div className="account-grid">
        <section className="surface">
          <h2>Meus dados</h2>
          <RemoteState loading={profile.loading} error={profile.error} retry={profile.reload} />
          {!profile.loading && !profile.error && (
            <form className="app-form" onSubmit={save} key={profile.data?.display_name ?? 'new'}>
              <label>
                Nome
                <input
                  name="name"
                  defaultValue={
                    profile.data?.display_name ?? String(auth.session?.user.user_metadata.display_name ?? '')
                  }
                  minLength={2}
                  maxLength={120}
                  autoComplete="name"
                  required
                />
              </label>
              <label>
                E-mail
                <input value={auth.session?.user.email ?? ''} readOnly aria-readonly="true" />
              </label>
              <label>
                Telefone <small>(opcional)</small>
                <input
                  name="phone"
                  type="tel"
                  data-validate="phone"
                  data-mask="phone"
                  inputMode="numeric"
                  defaultValue={formatPhone(profile.data?.phone ?? '')}
                  minLength={8}
                  maxLength={30}
                  autoComplete="tel"
                />
              </label>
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
              <button className="primary-button" disabled={busy}>
                {busy ? 'Salvando…' : 'Salvar meus dados'}
              </button>
              <Link className="form-link" to="/recuperar-acesso">
                Recuperar ou alterar minha senha
              </Link>
            </form>
          )}
        </section>
        <div className="account-links">
          <Link className="account-link" to="/agendamentos">
            <CalendarDays />
            <span>
              <strong>Meus agendamentos</strong>
              <small>Próximos cuidados e histórico</small>
            </span>
            <ArrowRight size={18} />
          </Link>
          {auth.access.some((item) => item.is_admin) && (
            <Link className="account-link" to="/admin">
              <LayoutDashboard />
              <span>
                <strong>Administração Zelupia</strong>
                <small>Acompanhe toda a plataforma</small>
              </span>
              <ArrowRight size={18} />
            </Link>
          )}
          {auth.access.some((item) => item.establishment_id) && (
            <Link className="account-link" to="/painel">
              <Building2 />
              <span>
                <strong>
                  {auth.access.some((item) => item.permission === 'owner') ? 'Painel do meu espaço' : 'Meu trabalho'}
                </strong>
                <small>
                  {auth.access.some((item) => item.permission === 'owner')
                    ? 'Agenda, equipe e serviços'
                    : 'Minha agenda e meus horários'}
                </small>
              </span>
              <ArrowRight size={18} />
            </Link>
          )}
          <Link className="account-link" to="/cadastrar-espaco">
            <Building2 />
            <span>
              <strong>Tenho um espaço</strong>
              <small>
                {trial.data
                  ? `Teste grátis por ${trial.data.trial_days} dias. Cadastre seu negócio na Zelupia`
                  : 'Cadastre seu negócio na Zelupia'}
              </small>
            </span>
            <ArrowRight size={18} />
          </Link>
          <div className="information">
            <ShieldCheck size={22} />
            <span>
              Seus dados pessoais ficam protegidos. Espaços acessam apenas informações necessárias aos seus
              atendimentos.
            </span>
          </div>
          <button className="text-button danger-text" onClick={signOut}>
            <LogOut size={17} /> Sair da minha conta
          </button>
          <section className="surface security-panel" id="seguranca">
            <h2>Segurança</h2>
            <MfaSetup />
            <div>
              <h3>Aparelhos conectados</h3>
              <p className="field-caption">
                Esqueceu a conta aberta em outro celular ou computador? Desconecte todos de uma vez.
              </p>
              {confirmAll ? (
                <div className="row-actions">
                  <button className="danger-button" onClick={() => void signOutEverywhere()}>
                    Sair de todos os aparelhos
                  </button>
                  <button className="text-button" onClick={() => setConfirmAll(false)}>
                    Voltar
                  </button>
                </div>
              ) : (
                <button className="secondary-button" onClick={() => setConfirmAll(true)}>
                  <LogOut size={16} /> Sair de todos os aparelhos
                </button>
              )}
            </div>
          </section>
        </div>
      </div>
    </section>
  );
}
