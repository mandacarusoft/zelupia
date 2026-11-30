import { useState, type FormEvent } from 'react';
import { Link } from 'react-router-dom';
import { KeyRound, ShieldCheck, UserCheck, UserMinus } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { friendlyError } from '../../lib/errors';
import { RemoteState } from '../../components/RemoteState';
import { useTeam, type TeamMember } from './useTeam';
import { PASSWORD_MESSAGE, PASSWORD_PATTERN } from '../../lib/password';
import { useReauth } from '../auth/reauth-context';

/** "Acessos da equipe": quem entra no painel e com qual perfil. */
export function TeamPage({ spaceId, canEdit, isOwner }: { spaceId: string; canEdit: boolean; isOwner: boolean }) {
  const team = useTeam(spaceId, isOwner);
  const reauth = useReauth();
  const [busy, setBusy] = useState('');
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const [confirm, setConfirm] = useState<TeamMember | null>(null);
  async function remove(member: TeamMember) {
    const professionalId = member.professional_id;
    if (!professionalId || busy) return;
    setBusy(member.user_id);
    setError('');
    try {
      const result = await reauth.run(() =>
        requireSupabase().rpc('remove_professional_access', {
          p_professional: professionalId,
        }),
      );
      if (result.error) throw result.error;
      setMessage(`${member.display_name} não tem mais acesso ao painel. A conta continua existindo como cliente.`);
      setConfirm(null);
      team.reload();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy('');
    }
  }
  if (!isOwner)
    return (
      <div className="surface dashboard-empty">
        <ShieldCheck size={32} />
        <h2>Acessos protegidos</h2>
        <p>Somente o dono do espaço consulta e altera os acessos da equipe.</p>
      </div>
    );
  return (
    <section className="surface table-surface">
      <div className="panel-heading">
        <div>
          <h2>Quem entra no painel</h2>
          <p>
            <strong>Dono</strong> controla tudo. <strong>Funcionário</strong> vê só a própria visão geral, a própria
            agenda e os próprios horários. Para dar acesso a alguém da equipe, abra{' '}
            <Link to={`/painel/profissionais?espaco=${spaceId}`}>Profissionais</Link> e use "Acesso ao sistema".
          </p>
        </div>
      </div>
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
      {confirm && (
        <div className="inline-confirm">
          <span>
            Tirar o acesso de <strong>{confirm.display_name}</strong> ao painel? A agenda e o cadastro do profissional
            continuam.
          </span>
          <button className="danger-button" disabled={Boolean(busy)} onClick={() => void remove(confirm)}>
            Tirar acesso
          </button>
          <button className="text-button" onClick={() => setConfirm(null)}>
            Voltar
          </button>
        </div>
      )}
      <RemoteState loading={team.loading} error={team.error} retry={team.reload} />
      {team.data && (
        <div className="table-scroll">
          <table className="data-table">
            <thead>
              <tr>
                <th>Pessoa</th>
                <th>Perfil</th>
                <th>Profissional na agenda</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {team.data.map((member) => (
                <tr key={member.user_id}>
                  <td>
                    <strong>{member.display_name || 'Perfil ainda não preenchido'}</strong>
                    <small>{member.email}</small>
                  </td>
                  <td>
                    <span className={`status-badge ${member.permission === 'owner' ? 'approved' : 'completed'}`}>
                      {member.permission === 'owner'
                        ? member.professional_id
                          ? 'Dono + atende'
                          : 'Dono'
                        : 'Funcionário'}
                    </span>
                    {member.pending_password && <small>Ainda não fez o primeiro acesso</small>}
                  </td>
                  <td>{member.professional_name ?? '—'}</td>
                  <td>
                    {canEdit && member.permission === 'staff' && member.professional_id && (
                      <button className="text-button danger-text" onClick={() => setConfirm(member)}>
                        <UserMinus size={15} /> Tirar acesso
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}

/** Bloco "Acesso ao sistema" no cadastro do profissional (fica fora do formulário do profissional). */
export function ProfessionalAccess({
  professional,
  member,
  canEdit,
  isMe,
  changed,
}: {
  professional: { id: string; display_name: string };
  member: TeamMember | null;
  canEdit: boolean;
  isMe: boolean;
  changed: (message: string) => void;
}) {
  const reauth = useReauth();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [needsPassword, setNeedsPassword] = useState(false);
  const [confirmRemove, setConfirmRemove] = useState(false);
  async function give(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    const password = String(form.get('temp_password') ?? '');
    if (password && password !== String(form.get('temp_confirm') ?? '')) {
      setError('As senhas provisórias precisam ser iguais.');
      return;
    }
    setBusy(true);
    setError('');
    try {
      const result = await reauth.run(() =>
        requireSupabase().rpc('give_professional_access', {
          p_professional: professional.id,
          p_email: String(form.get('access_email')),
          ...(password ? { p_password: password } : {}),
        }),
      );
      if (result.error) throw result.error;
      changed(
        result.data === 'created'
          ? `Acesso criado para ${professional.display_name}. Passe o e-mail e a senha provisória; no primeiro login a pessoa cria a senha dela.`
          : `${professional.display_name} já tinha conta na Zelupia e agora acessa a área da equipe com a senha de sempre.`,
      );
    } catch (cause) {
      const text = friendlyError(cause);
      if (/ainda não tem conta/i.test(text)) setNeedsPassword(true);
      setError(text);
    } finally {
      setBusy(false);
    }
  }
  async function remove() {
    if (busy) return;
    setBusy(true);
    setError('');
    try {
      const result = await reauth.run(() =>
        requireSupabase().rpc('remove_professional_access', { p_professional: professional.id }),
      );
      if (result.error) throw result.error;
      changed(`${professional.display_name} não tem mais acesso ao painel.`);
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  return (
    <section className="professional-access">
      <h3>
        <KeyRound size={18} /> Acesso ao sistema
      </h3>
      {member ? (
        <div className="access-linked">
          <UserCheck size={20} />
          <div>
            <strong>{member.email}</strong>
            <small>
              {member.permission === 'owner'
                ? 'Dono do espaço que também atende: vê o painel completo e "Minha agenda".'
                : 'Funcionário: vê a própria visão geral, agenda e horários.'}
              {member.pending_password ? ' Ainda não fez o primeiro acesso.' : ''}
            </small>
          </div>
          {canEdit && member.permission === 'staff' && !confirmRemove && (
            <button type="button" className="text-button danger-text" onClick={() => setConfirmRemove(true)}>
              Tirar acesso
            </button>
          )}
          {confirmRemove && (
            <span className="row-actions">
              <button type="button" className="danger-button" disabled={busy} onClick={() => void remove()}>
                Confirmar
              </button>
              <button type="button" className="text-button" onClick={() => setConfirmRemove(false)}>
                Voltar
              </button>
            </span>
          )}
        </div>
      ) : canEdit ? (
        <form className="app-form" onSubmit={give}>
          <p className="field-caption">
            Com acesso, a pessoa entra na Zelupia e vê só a própria agenda e os próprios horários.
            {isMe ? '' : ' Se você também atende aqui, use o seu próprio e-mail no seu cadastro de profissional.'}
          </p>
          <div className="form-columns">
            <label>
              E-mail de acesso
              <input
                name="access_email"
                type="email"
                data-mask="email"
                required
                maxLength={254}
                placeholder="funcionario@exemplo.com"
                onChange={() => setNeedsPassword(false)}
              />
            </label>
            <label>
              Função
              <input value="Funcionário" readOnly aria-readonly="true" />
            </label>
          </div>
          <details className="temp-password" open={needsPassword}>
            <summary>A pessoa ainda não tem conta? Defina uma senha provisória</summary>
            <div className="form-columns">
              <label>
                Senha provisória
                <input
                  name="temp_password"
                  type="text"
                  autoComplete="off"
                  minLength={10}
                  maxLength={72}
                  required={needsPassword}
                  pattern={PASSWORD_PATTERN}
                  data-pattern-message={PASSWORD_MESSAGE}
                  placeholder="10+ caracteres, com A-Z, a-z e número"
                />
              </label>
              <label>
                Repita a senha
                <input
                  name="temp_confirm"
                  type="text"
                  autoComplete="off"
                  minLength={10}
                  maxLength={72}
                  data-match="temp_password"
                  required={needsPassword}
                />
              </label>
            </div>
            <small className="field-caption">
              No primeiro login, a Zelupia pede para a pessoa criar a senha dela. Você não fica sabendo a senha final.
            </small>
          </details>
          {error && (
            <div className="notice error" role="alert">
              {error}
            </div>
          )}
          <button className="primary-button" disabled={busy}>
            {busy ? 'Liberando…' : 'Liberar acesso'}
          </button>
        </form>
      ) : (
        <p className="field-caption">Sem acesso ao sistema.</p>
      )}
      {member && error && (
        <div className="notice error" role="alert">
          {error}
        </div>
      )}
    </section>
  );
}
