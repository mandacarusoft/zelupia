import { useEffect, useRef, useState } from 'react';
import { Link, Route, Routes, useLocation } from 'react-router-dom';
import { ArrowRight, CalendarDays, ChevronDown, MapPin, ShieldCheck, UserRound } from 'lucide-react';
import { Navigation } from '../components/Navigation';
import { CatalogPage } from '../features/catalog/CatalogPage';
import { DetailPage } from '../features/catalog/DetailPage';

function FuturePage({ profile = false }: { profile?: boolean }) {
  return <section className="future-page"><span className="future-icon">{profile ? <UserRound size={36} /> : <CalendarDays size={36} />}</span><span className="eyebrow">ESTAMOS SÓ COMEÇANDO</span><h1>{profile ? 'Seu cuidado tem seu espaço.' : 'Seus próximos bons momentos.'}</h1><p>{profile ? 'Em breve, você poderá criar sua conta e encontrar seus dados e preferências por aqui.' : 'Seus agendamentos aparecerão aqui quando a reserva de serviços estiver disponível.'}</p><div className="information"><ShieldCheck size={21} /><span>O banco PostgreSQL e o Supabase Auth já estão configurados localmente. A interface de contas e a confirmação de reservas serão habilitadas nas próximas etapas.</span></div><Link className="primary-button" to="/">Explorar os espaços <ArrowRight size={17} /></Link></section>;
}
function NotFound() { return <section className="future-page"><span className="eyebrow">PÁGINA NÃO ENCONTRADA</span><h1>Vamos encontrar um novo caminho?</h1><Link className="primary-button" to="/">Ir para o início <ArrowRight size={16} /></Link></section>; }
export function App() {
  const [city, setCity] = useState('Ipaumirim');
  const location = useLocation();
  const main = useRef<HTMLElement>(null);
  useEffect(() => { window.scrollTo({ top: 0 }); main.current?.focus(); document.title = `${location.pathname === '/perfil' ? 'Perfil' : location.pathname === '/agendamentos' ? 'Agendamentos' : 'Seu próximo cuidado'} · Zelupia`; }, [location.pathname]);
  return <><a className="skip-link" href="#conteudo">Pular para o conteúdo</a><header className="site-header"><div className="header-inner"><Link to="/" className="brand" aria-label="Zelupia, início"><img src="/brand/zelupia.png" alt="Zelupia" width="174" height="60" /></Link><span className="header-divider" /><label className="location-select"><MapPin size={20} /><span><small>Seu cuidado em</small><select aria-label="Selecionar cidade" value={city} onChange={e => setCity(e.target.value)}><option value="Ipaumirim">Ipaumirim, CE</option><option value="Lavras da Mangabeira">Lavras da Mangabeira, CE</option><option value="Icó">Icó, CE</option></select></span><ChevronDown size={15} /></label><Navigation desktop /><span className="header-tag"><span /> Feito para cuidar de você</span></div></header><main id="conteudo" ref={main} tabIndex={-1} className="page-shell"><div className="demo-label"><span /> Versão demonstrativa <span className="demo-separator">·</span> <span className="demo-detail">Explore com dados fictícios</span></div><Routes><Route path="/" element={<CatalogPage city={city} />} /><Route path="/buscar" element={<CatalogPage city={city} />} /><Route path="/agendamentos" element={<FuturePage />} /><Route path="/perfil" element={<FuturePage profile />} /><Route path="/espacos/:id" element={<DetailPage />} /><Route path="*" element={<NotFound />} /></Routes><footer className="site-footer"><span>Zelupia<span className="footer-dot">.</span> <small>Cuidar de você faz bem.</small></span><small>Feito com cuidado, no Ceará. <span>© {new Date().getFullYear()} Zelupia</span></small></footer></main><Navigation /></>;
}

