import { Link } from 'react-router-dom';
import { ChevronDown, MapPin } from 'lucide-react';
import { Navigation } from './Navigation';
import type { CityOption } from '../lib/cities';
import { useAuth } from '../features/auth/auth-context';

type Props = { city: string; cities: CityOption[]; onCityChange: (city: string) => void };

export function SiteHeader({ city, cities, onCityChange }: Props) {
  const auth = useAuth();
  // Aparece só para quem já tem um espaço (dono) ou faz parte de uma equipe (funcionário).
  const owner = auth.access.some((item) => item.permission === 'owner');
  const staff = auth.access.some((item) => item.permission === 'staff');
  return (
    <header className="site-header">
      <div className="header-inner">
        <Link to="/" className="brand" aria-label="Zelupia, início">
          <img src="/brand/zelupia.png" alt="Zelupia" width="174" height="60" />
        </Link>
        <span className="header-divider" />
        <label className="location-select">
          <MapPin size={20} />
          <span>
            <small>Seu cuidado em</small>
            <select aria-label="Selecionar cidade" value={city} onChange={(event) => onCityChange(event.target.value)}>
              {cities.map((option) => (
                <option key={option.city} value={option.city}>
                  {option.city}, {option.state_code}
                </option>
              ))}
            </select>
          </span>
          <ChevronDown size={15} />
        </label>
        <Navigation desktop />
        {(owner || staff) && (
          <Link className="header-business-link" to="/painel">
            {owner ? 'Sou um espaço' : 'Meu trabalho'}
          </Link>
        )}
      </div>
    </header>
  );
}
