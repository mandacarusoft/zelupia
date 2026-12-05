import { useEffect, useRef, useState } from 'react';
import { Clock, ShieldAlert } from 'lucide-react';
import { useAuth } from './auth-context';
import { requireSupabase } from '../../lib/supabase';
import { ACTIVITY_KEY, IDLE_WARNING_MS, idleRemaining, idleRole, lastActivity, markActivity } from '../../lib/session';

const EVENTS = ['pointerdown', 'keydown', 'scroll', 'touchstart', 'wheel'] as const;
/** A cada quanto tempo o app confere se esta ainda é a sessão ativa da conta. */
const SESSION_CHECK_MS = 15_000;

/**
 * Saída automática por inatividade (30 min cliente/administração, 2 h dono/funcionário).
 * A última atividade fica no localStorage: vale para todas as abas e também quando o
 * aparelho ficou fechado (ao voltar, se o tempo passou, a sessão é encerrada).
 */
export function SessionGuard() {
  const auth = useAuth();
  const [warning, setWarning] = useState(0);
  const [loginAlert, setLoginAlert] = useState<string | null>(null);
  const [alertBusy, setAlertBusy] = useState(false);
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

  // Uma conta, um aparelho: se a conta entrou em outro lugar (ou alguém usou
  // "Sair de todos os aparelhos"), este aparelho sai sozinho em poucos segundos.
  useEffect(() => {
    if (!active) return;
    let stopped = false;
    async function check() {
      if (stopped || signingOut.current || document.visibilityState !== 'visible') return;
      const { data, error } = await requireSupabase().rpc('session_status');
      if (stopped || error || !data || signingOut.current) return;
      const status = data as { active?: boolean; alert_at?: string | null };
      setLoginAlert(status.alert_at ?? null);
      if (status.active !== false) return;
      signingOut.current = true;
      try {
        await auth.signOut('local');
      } catch {
        // a sessão já não vale no servidor; segue para a tela de entrada
      } finally {
        window.location.assign('/entrar?motivo=outro-aparelho');
      }
    }
    void check();
    const timer = window.setInterval(() => void check(), SESSION_CHECK_MS);
    const onVisible = () => void check();
    document.addEventListener('visibilitychange', onVisible);
    window.addEventListener('focus', onVisible);
    return () => {
      stopped = true;
      window.clearInterval(timer);
      document.removeEventListener('visibilitychange', onVisible);
      window.removeEventListener('focus', onVisible);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [active, auth.session?.user.id]);

  // Outras abas do mesmo navegador: se a sessão foi apagada em uma aba, todas saem juntas.
  useEffect(() => {
    if (!active) return;
    const onStorage = (event: StorageEvent) => {
      if (!event.key || !event.key.startsWith('sb-') || !event.key.includes('auth-token') || event.newValue) return;
      if (signingOut.current) return;
      signingOut.current = true;
      void requireSupabase()
        .auth.signOut({ scope: 'local' })
        .finally(() => window.location.assign('/entrar?motivo=desconectado'));
    };
    window.addEventListener('storage', onStorage);
    return () => window.removeEventListener('storage', onStorage);
  }, [active]);

  async function dismissAlert() {
    setAlertBusy(true);
    try {
      await requireSupabase().rpc('dismiss_login_alert');
    } finally {
      setLoginAlert(null);
      setAlertBusy(false);
    }
  }
  // "Não fui eu": derruba todas as sessões e leva para trocar a senha pelo e-mail.
  async function notMe() {
    setAlertBusy(true);
    signingOut.current = true;
    try {
      await requireSupabase().rpc('dismiss_login_alert');
      await requireSupabase().rpc('end_all_sessions');
      await auth.signOut('global');
    } catch {
      // mesmo com falha, segue para a recuperação de senha
    } finally {
      window.location.assign('/recuperar-acesso');
    }
  }

  if (active && loginAlert && !warning)
    return (
      <div
        className="idle-warning"
        role="alertdialog"
        aria-labelledby="login-alert-title"
        aria-describedby="login-alert-text"
      >
        <div className="idle-card surface">
          <ShieldAlert size={28} aria-hidden="true" />
          <h2 id="login-alert-title">Alguém digitou sua senha em outro aparelho</h2>
          <p id="login-alert-text">
            Em {new Date(loginAlert).toLocaleString('pt-BR', { dateStyle: 'short', timeStyle: 'short' })}, sua senha foi
            usada em outro lugar, mas o código da verificação em duas etapas não foi informado, então ninguém entrou. Se
            não foi você, troque sua senha agora.
          </p>
          <div className="row-actions">
            <button className="primary-button" autoFocus disabled={alertBusy} onClick={() => void notMe()}>
              Não fui eu, trocar a senha
            </button>
            <button className="text-button" disabled={alertBusy} onClick={() => void dismissAlert()}>
              Fui eu
            </button>
          </div>
        </div>
      </div>
    );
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
