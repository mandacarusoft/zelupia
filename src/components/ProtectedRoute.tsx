import type { ReactNode } from 'react';
import { Link, Navigate, useLocation } from 'react-router-dom';
import { useAuth } from '../features/auth/auth-context';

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
