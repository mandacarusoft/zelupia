import { useEffect, useRef, useState } from 'react';
import { Clock } from 'lucide-react';
import { useAuth } from './auth-context';
import { ACTIVITY_KEY, IDLE_WARNING_MS, idleRemaining, idleRole, lastActivity, markActivity } from '../../lib/session';

const EVENTS = ['pointerdown', 'keydown', 'scroll', 'touchstart', 'wheel'] as const;

/**
 * Saída automática por inatividade (30 min cliente/administração, 2 h dono/funcionário).
 * A última atividade fica no localStorage: vale para todas as abas e também quando o
 * aparelho ficou fechado (ao voltar, se o tempo passou, a sessão é encerrada).
 */
export function SessionGuard() {
  const auth = useAuth();
  const [warning, setWarning] = useState(0);
  const role = idleRole(auth.access);
  const signingOut = useRef(false);
  const active = Boolean(auth.session) && !auth.loading;

  useEffect(() => {
    if (!active) return;
    signingOut.current = false;
    // Primeira entrada nesta sessão: começa a contar agora.
    if (!lastActivity()) markActivity();
    let throttle = 0;
    const onActivity = () => {
      const now = Date.now();
      if (now - throttle < 15_000) return;
      throttle = now;
      markActivity(now);
    };
    for (const name of EVENTS) window.addEventListener(name, onActivity, { passive: true });

    async function expire() {
      if (signingOut.current) return;
      signingOut.current = true;
      try {
        await auth.signOut('local');
      } finally {
        window.localStorage.removeItem(ACTIVITY_KEY);
        window.location.assign('/entrar?motivo=inatividade');
      }
    }
    const check = () => {
      const remaining = idleRemaining(lastActivity(), role);
      if (remaining <= 0) void expire();
      else setWarning(remaining <= IDLE_WARNING_MS ? Math.ceil(remaining / 1000) : 0);
    };
    check();
    const timer = window.setInterval(check, 5_000);
    const onVisible = () => document.visibilityState === 'visible' && check();
    document.addEventListener('visibilitychange', onVisible);
    return () => {
      for (const name of EVENTS) window.removeEventListener(name, onActivity);
      window.clearInterval(timer);
      document.removeEventListener('visibilitychange', onVisible);
    };
    // auth.signOut é estável o suficiente; reinicia só quando muda a sessão ou o perfil.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [active, role, auth.session?.user.id]);

  if (!active || !warning) return null;
  return (
    <div className="idle-warning" role="alertdialog" aria-labelledby="idle-title" aria-describedby="idle-text">
      <div className="idle-card surface">
        <Clock size={28} aria-hidden="true" />
        <h2 id="idle-title">Você ainda está aí?</h2>
        <p id="idle-text">Por segurança, sua sessão vai ser encerrada em {warning} segundos por falta de uso.</p>
        <div className="row-actions">
          <button
            className="primary-button"
            autoFocus
            onClick={() => {
              markActivity();
              setWarning(0);
            }}
          >
            Continuar conectado
          </button>
          <button
            className="text-button"
            onClick={() => {
              signingOut.current = true;
              void auth.signOut('local').finally(() => window.location.assign('/entrar'));
            }}
          >
            Sair agora
          </button>
        </div>
      </div>
    </div>
  );
}
