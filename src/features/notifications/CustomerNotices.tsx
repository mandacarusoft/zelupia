import { useState } from 'react';
import { Link, useLocation } from 'react-router-dom';
import { CalendarX2, CalendarClock } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { useAuth } from '../auth/auth-context';
import { describeNotification, type AppNotification } from '../../lib/notifications';
import { useNotifications } from './notifications-context';

/** Telas em que o aviso não deve atrapalhar (entrada, código, troca de senha). */
const QUIET = ['/entrar', '/cadastro', '/verificacao', '/primeiro-acesso', '/recuperar-acesso', '/redefinir-senha'];

/**
 * Aviso para o cliente quando o espaço cancela ou remarca o horário dele.
 * Aparece em qualquer tela (e em qualquer aparelho) até a pessoa marcar como visto.
 */
export function CustomerNotices() {
  const auth = useAuth();
  const location = useLocation();
  const { counts, refresh } = useNotifications();
  const [busy, setBusy] = useState(false);
  const show = Boolean(auth.session) && counts.customer > 0 && !QUIET.includes(location.pathname);
  const list = useRemote(`customer-notices:${auth.session?.user.id}:${show}:${counts.customer}`, async (signal) => {
    if (!show) return [];
    const result = await requireSupabase()
      .rpc('my_notifications', { p_audience: 'customer', p_limit: 10 })
      .abortSignal(signal);
    if (result.error) throw result.error;
    return (result.data as AppNotification[]).filter((item) => !item.read_at);
  });
  const unread = list.data ?? [];
  if (!show || !unread.length) return null;

  async function markRead(ids: string[] | null) {
    setBusy(true);
    try {
      await requireSupabase().rpc('mark_notifications_read', { p_ids: ids, p_audience: 'customer' });
    } finally {
      setBusy(false);
      refresh();
    }
  }

  return (
    <div className="idle-warning" role="alertdialog" aria-labelledby="notices-title">
      <div className="idle-card surface notice-card">
        <h2 id="notices-title">
          {unread.length === 1 ? 'Aviso sobre seu agendamento' : 'Avisos sobre seus agendamentos'}
        </h2>
        <ul className="notice-list">
          {unread.map((item) => {
            const text = describeNotification(item);
            const Icon = item.kind === 'cancelled' ? CalendarX2 : CalendarClock;
            return (
              <li key={item.id} className={`notice-item ${item.kind}`}>
                <Icon size={24} aria-hidden="true" />
                <div>
                  <strong>{text.title}</strong>
                  <p>{text.text}</p>
                  {text.reason && <p className="notice-reason">Motivo: {text.reason}</p>}
                  {item.kind === 'cancelled' && item.data.space_slug && (
                    <Link
                      className="text-button"
                      to={`/espacos/${item.data.space_slug}`}
                      onClick={() => void markRead([item.id])}
                    >
                      Agendar de novo
                    </Link>
                  )}
                </div>
              </li>
            );
          })}
        </ul>
        <div className="row-actions">
          <button className="primary-button" autoFocus disabled={busy} onClick={() => void markRead(null)}>
            Entendi
          </button>
          <Link className="text-button" to="/agendamentos" onClick={() => void markRead(null)}>
            Ver meus agendamentos
          </Link>
        </div>
      </div>
    </div>
  );
}
