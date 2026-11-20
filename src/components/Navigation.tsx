import { CalendarDays, House, Search, UserRound } from 'lucide-react';
import { NavLink } from 'react-router-dom';

const links = [
  { to: '/', label: 'Início', icon: House },
  { to: '/buscar', label: 'Buscar', icon: Search },
  { to: '/agendamentos', label: 'Agendamentos', icon: CalendarDays },
  { to: '/perfil', label: 'Perfil', icon: UserRound },
];
export function Navigation({ desktop = false }: { desktop?: boolean }) {
  return (
    <nav
      className={desktop ? 'desktop-nav' : 'bottom-nav'}
      aria-label={desktop ? 'Navegação principal' : 'Navegação móvel'}
    >
      {links.map(({ to, label, icon: Icon }) => (
        <NavLink
          end={to === '/'}
          key={to}
          to={to}
          className={({ isActive }) => (isActive ? 'nav-link active' : 'nav-link')}
        >
          <Icon size={21} />
          <span>{label}</span>
        </NavLink>
      ))}
    </nav>
  );
}
