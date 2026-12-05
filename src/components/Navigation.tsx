import { BriefcaseBusiness, Building2, CalendarDays, House, Search, UserRound } from 'lucide-react';
import { NavLink } from 'react-router-dom';
import { useAuth } from '../features/auth/auth-context';
import { useNotifications } from '../features/notifications/notifications-context';

const links = [
  { to: '/', label: 'Início', icon: House },
  { to: '/buscar', label: 'Buscar', icon: Search },
  { to: '/agendamentos', label: 'Agendamentos', icon: CalendarDays },
  { to: '/perfil', label: 'Perfil', icon: UserRound },
];
export function Navigation({ desktop = false }: { desktop?: boolean }) {
  const auth = useAuth();
  const { counts } = useNotifications();
  // Só aparece depois que a pessoa tem um espaço (dono) ou foi ligada a uma equipe (funcionário).
  const owner = auth.access.some((item) => item.permission === 'owner');
  const staff = auth.access.some((item) => item.permission === 'staff');
  // No computador o atalho fica só no link roxo do cabeçalho; no celular, no menu de baixo.
  const items = [
    ...links,
    ...(desktop
      ? []
      : owner
        ? [{ to: '/painel', label: 'Sou um espaço', icon: Building2 }]
        : staff
          ? [{ to: '/painel', label: 'Meu trabalho', icon: BriefcaseBusiness }]
          : []),
  ];
  return (
    <nav
      className={desktop ? 'desktop-nav' : 'bottom-nav'}
      aria-label={desktop ? 'Navegação principal' : 'Navegação móvel'}
    >
      {items.map(({ to, label, icon: Icon }) => (
        <NavLink
          end={to === '/'}
          key={to}
          to={to}
          className={({ isActive }) => (isActive ? 'nav-link active' : 'nav-link')}
        >
          <span className="nav-icon">
            <Icon size={21} />
            {to === '/agendamentos' && counts.customer > 0 && (
              <span className="notice-badge" aria-label={`${counts.customer} avisos novos`}>
                {counts.customer > 9 ? '9+' : counts.customer}
              </span>
            )}
          </span>
          <span>{label}</span>
        </NavLink>
      ))}
    </nav>
  );
}
