import { useState, type FormEvent } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { ArrowRight, Building2, CalendarDays, LayoutDashboard, LogOut, ShieldCheck, UserRound } from 'lucide-react';
import { useAuth } from '../auth/auth-context';
import { useRemote } from '../../lib/useRemote';
import { requireSupabase } from '../../lib/supabase';
import { friendlyError } from '../../lib/errors';
import { RemoteState } from '../../components/RemoteState';

export function ProfilePage() {
  const auth = useAuth();
  const navigate = useNavigate();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');
  const profile = useRemote(`profile:${auth.session?.user.id}`, async (signal) => {
    const result = await requireSupabase()
      .from('profiles')
      .select('id,display_name,phone,created_at')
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
        <span className="account-avatar">
          <UserRound size={27} />
        </span>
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
                  defaultValue={profile.data?.phone ?? ''}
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
                <strong>Painel do meu espaço</strong>
                <small>Agenda, equipe e serviços</small>
              </span>
              <ArrowRight size={18} />
            </Link>
          )}
          <Link className="account-link" to="/cadastrar-espaco">
            <Building2 />
            <span>
              <strong>Tenho um espaço</strong>
              <small>Cadastre seu negócio na Zelupia</small>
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
        </div>
      </div>
    </section>
  );
}
