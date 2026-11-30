import type { ReactNode } from 'react';
import { Link, Navigate, useLocation } from 'react-router-dom';
import { useAuth } from '../features/auth/auth-context';
import { MfaSetup } from '../features/auth/MfaSetup';

export function ProtectedRoute({ children, admin = false }: { children: ReactNode; admin?: boolean }) {
  const auth = useAuth();
  const location = useLocation();
  if (auth.loading)
    return (
      <div className="route-loading" role="status">
        Preparando seu espaço…
      </div>
    );
  if (!auth.session)
    return <Navigate to={`/entrar?voltar=${encodeURIComponent(location.pathname + location.search)}`} replace />;
  if (auth.recovery) return <Navigate to="/redefinir-senha" replace />;
  // Duas etapas: entrou só com a senha, falta o código.
  if (auth.mfaPending && location.pathname !== '/verificacao')
    return <Navigate to={`/verificacao?voltar=${encodeURIComponent(location.pathname + location.search)}`} replace />;
  // Conta criada pelo dono do espaço: troca a senha provisória antes de qualquer coisa.
  if (auth.session.user.user_metadata?.must_change_password === true && location.pathname !== '/primeiro-acesso')
    return <Navigate to="/primeiro-acesso" replace />;
  if (auth.accessError)
    return (
      <div className="empty-state" role="alert">
        <h2>Não foi possível verificar o acesso</h2>
        <p>{auth.accessError}</p>
        <button className="primary-button" onClick={auth.refreshAccess}>
          Tentar novamente
        </button>
      </div>
    );
  // A administração da plataforma exige verificação em duas etapas.
  if (admin && auth.access.some((access) => access.is_admin) && !auth.hasMfa)
    return (
      <div className="empty-state security-required">
        <h1>Proteja a administração</h1>
        <p>Para acessar a administração da Zelupia, ative a verificação em duas etapas.</p>
        <MfaSetup required />
      </div>
    );
  if (admin && !auth.access.some((access) => access.is_admin))
    return (
      <div className="empty-state">
        <h1>Acesso restrito à Zelupia</h1>
        <p>Sua conta não possui permissão administrativa da plataforma.</p>
        <Link className="primary-button" to="/perfil">
          Voltar à minha conta
        </Link>
      </div>
    );
  return children;
}
