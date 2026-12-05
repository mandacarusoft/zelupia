import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import { playChime, unlockSoundOnInteraction } from '../../lib/sound';
import { requireSupabase } from '../../lib/supabase';
import { useAuth } from '../auth/auth-context';
import { NotificationsContext, type NotificationCounts } from './notifications-context';

const EMPTY: NotificationCounts = { customer: 0, team: 0 };
/** De quanto em quanto tempo o app procura avisos novos (também com a aba em segundo plano). */
const POLL_MS = 30_000;

/** Contagem de avisos não vistos (cancelamentos e remarcações), compartilhada pelo app. */
export function NotificationsProvider({ children }: { children: ReactNode }) {
  const auth = useAuth();
  // Guarda de quem é a contagem: ao trocar de conta, nada da anterior aparece.
  const [state, setState] = useState<{ user: string | null; counts: NotificationCounts }>({
    user: null,
    counts: EMPTY,
  });
  const [revision, setRevision] = useState(0);
  const refresh = useCallback(() => setRevision((value) => value + 1), []);
  const userId = auth.session && !auth.loading ? auth.session.user.id : null;
  // Última contagem vista: se aumentar enquanto o app está aberto, toca o som de mensagem.
  const last = useRef<{ user: string; total: number } | null>(null);

  useEffect(() => unlockSoundOnInteraction(), []);

  useEffect(() => {
    if (!userId) return;
    let stopped = false;
    async function load() {
      if (stopped) return;
      const { data, error } = await requireSupabase().rpc('unread_notifications');
      if (stopped || error || !data) return;
      const value = data as Partial<NotificationCounts>;
      const next = { customer: Number(value.customer ?? 0), team: Number(value.team ?? 0) };
      const total = next.customer + next.team;
      // Na primeira consulta (ao abrir o app) não toca: só quando chega aviso novo depois.
      if (last.current?.user === userId && total > last.current.total) playChime();
      last.current = { user: userId!, total };
      setState({ user: userId, counts: next });
    }
    void load();
    const timer = window.setInterval(() => void load(), POLL_MS);
    const onVisible = () => void load();
    document.addEventListener('visibilitychange', onVisible);
    window.addEventListener('focus', onVisible);
    return () => {
      stopped = true;
      window.clearInterval(timer);
      document.removeEventListener('visibilitychange', onVisible);
      window.removeEventListener('focus', onVisible);
    };
  }, [userId, revision]);

  const counts = userId && state.user === userId ? state.counts : EMPTY;
  return <NotificationsContext.Provider value={{ counts, refresh }}>{children}</NotificationsContext.Provider>;
}
