import { useEffect, useRef, useState } from 'react';
import { Bell, Volume2, VolumeX } from 'lucide-react';
import { setSoundEnabled, soundEnabled } from '../../lib/sound';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { RemoteState } from '../../components/RemoteState';
import { useAuth } from '../auth/auth-context';
import { describeNotification, type AppNotification } from '../../lib/notifications';
import { useNotifications } from './notifications-context';

/** Sino do painel: avisos de clientes que cancelaram ou remarcaram. */
export function TeamNotices() {
  const auth = useAuth();
  const { counts, refresh } = useNotifications();
  const [open, setOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const [sound, setSound] = useState(soundEnabled);
  const box = useRef<HTMLDivElement>(null);
  const list = useRemote(`team-notices:${auth.session?.user.id}:${open}:${counts.team}`, async (signal) => {
    if (!open) return [];
    const result = await requireSupabase()
      .rpc('my_notifications', { p_audience: 'team', p_limit: 20 })
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data as AppNotification[];
  });
  useEffect(() => {
    if (!open) return;
    const close = (event: MouseEvent | KeyboardEvent) => {
      if (event instanceof KeyboardEvent ? event.key === 'Escape' : !box.current?.contains(event.target as Node))
        setOpen(false);
    };
    document.addEventListener('mousedown', close);
    document.addEventListener('keydown', close);
    return () => {
      document.removeEventListener('mousedown', close);
      document.removeEventListener('keydown', close);
    };
  }, [open]);

  async function markAll() {
    setBusy(true);
    try {
      await requireSupabase().rpc('mark_notifications_read', { p_ids: null, p_audience: 'team' });
    } finally {
      setBusy(false);
      refresh();
    }
  }

  return (
    <div className="team-notices" ref={box}>
      <button
        className="icon-button notice-bell"
        aria-label={counts.team ? `${counts.team} avisos novos` : 'Avisos'}
        aria-expanded={open}
        onClick={() => setOpen(!open)}
      >
        <Bell size={20} />
        {counts.team > 0 && <span className="notice-badge">{counts.team > 9 ? '9+' : counts.team}</span>}
      </button>
      {open && (
        <div className="notice-panel surface" role="dialog" aria-label="Avisos">
          <div className="inline-heading">
            <strong>Avisos</strong>
            {counts.team > 0 && (
              <button className="text-button" disabled={busy} onClick={() => void markAll()}>
                Marcar como vistos
              </button>
            )}
          </div>
          <button
            className="text-button sound-toggle"
            aria-pressed={sound}
            onClick={() => {
              setSoundEnabled(!sound);
              setSound(!sound);
            }}
          >
            {sound ? <Volume2 size={15} /> : <VolumeX size={15} />}
            {sound ? 'Som dos avisos ligado' : 'Som dos avisos desligado'}
          </button>
          <RemoteState loading={list.loading} error={list.error} retry={list.reload} />
          {list.data && !list.data.length && <p className="field-caption">Nenhum aviso nos últimos 30 dias.</p>}
          <ul className="notice-list">
            {list.data?.map((item) => {
              const text = describeNotification(item);
              return (
                <li key={item.id} className={`notice-item ${item.kind}${item.read_at ? ' read' : ''}`}>
                  <div>
                    <strong>{text.title}</strong>
                    <p>{text.text}</p>
                    {text.reason && <p className="notice-reason">Motivo: {text.reason}</p>}
                    <small>{item.data.space_name}</small>
                  </div>
                </li>
              );
            })}
          </ul>
        </div>
      )}
    </div>
  );
}
