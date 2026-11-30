import { useState, type FormEvent } from 'react';
import { CalendarOff } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { useAuth } from '../auth/auth-context';
import { friendlyError } from '../../lib/errors';

export function BlockForm({ spaceId, timezone }: { spaceId: string; timezone: string }) {
  const auth = useAuth();
  const [open, setOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const professionals = useRemote(`block-professionals:${auth.session?.user.id}:${spaceId}`, async (signal) => {
    const result = await requireSupabase()
      .from('professionals')
      .select('id,display_name')
      .eq('establishment_id', spaceId)
      .order('display_name')
      .limit(100)
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
  async function block(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().rpc('block_local', {
        p_professional: String(form.get('professional')),
        p_start: String(form.get('start')),
        p_end: String(form.get('end')),
      });
      if (result.error) throw result.error;
      setMessage('Bloqueio criado. Use Atualizar na agenda para visualizá-lo.');
      setOpen(false);
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  return (
    <section className="surface block-panel">
      <div className="panel-heading">
        <div>
          <h2>
            <CalendarOff size={19} /> Ausências e bloqueios
          </h2>
          <p>Reserve um período sem atendimento. Reservas existentes não são canceladas automaticamente.</p>
        </div>
        <button className="secondary-button" onClick={() => setOpen(!open)}>
          {open ? 'Fechar' : 'Bloquear período'}
        </button>
      </div>
      {message && (
        <div className="notice success" role="status">
          {message}
        </div>
      )}
      {open && (
        <form className="app-form" onSubmit={block}>
          <label>
            Profissional
            <select name="professional" required>
              {professionals.data?.map((person) => (
                <option key={person.id} value={person.id}>
                  {person.display_name}
                </option>
              ))}
            </select>
          </label>
          <p className="field-caption">
            Informe as datas e horas do espaço: {timezone}. Máximo de 31 dias por bloqueio.
          </p>
          <div className="form-columns">
            <label>
              Início
              <input name="start" type="datetime-local" required />
            </label>
            <label>
              Término
              <input
                name="end"
                type="datetime-local"
                required
                data-after="start"
                data-after-message="O término precisa ser depois do início."
              />
            </label>
          </div>
          {error && (
            <div className="notice error" role="alert">
              {error}
            </div>
          )}
          {Boolean(professionals.error) && (
            <div className="notice error" role="alert">
              Não foi possível carregar profissionais.{' '}
              <button type="button" className="text-button" onClick={professionals.reload}>
                Tentar novamente
              </button>
            </div>
          )}
          <button className="primary-button" disabled={busy || professionals.loading || !professionals.data?.length}>
            {busy ? 'Bloqueando…' : 'Confirmar bloqueio'}
          </button>
        </form>
      )}
    </section>
  );
}
