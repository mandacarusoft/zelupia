import { lazy, Suspense, useEffect, useRef, useState } from 'react';
import { Link, Route, Routes, useLocation } from 'react-router-dom';
import { ChevronDown, MapPin } from 'lucide-react';
import { Navigation } from '../components/Navigation';
import { ProtectedRoute } from '../components/ProtectedRoute';
import { CatalogPage } from '../features/catalog/CatalogPage';
import { useAuth } from '../features/auth/auth-context';
import { useRemote } from '../lib/useRemote';
import { requireSupabase } from '../lib/supabase';

const Dashboard = lazy(() => import('../features/dashboard/Dashboard').then(module => ({ default: module.Dashboard })));
const AuthPage = lazy(() => import('../features/auth/AuthPage').then(module => ({ default: module.AuthPage })));
const ProfilePage = lazy(() => import('../features/account/ProfilePage').then(module => ({ default: module.ProfilePage })));
const CreateSpacePage = lazy(() => import('../features/account/CreateSpacePage').then(module => ({ default: module.CreateSpacePage })));
const AppointmentsPage = lazy(() => import('../features/booking/AppointmentsList').then(module => ({ default: module.AppointmentsPage })));
const DetailPage = lazy(() => import('../features/catalog/DetailPage').then(module => ({ default: module.DetailPage })));
function NotFound() { return <section className="future-page"><span className="eyebrow">PÁGINA NÃO ENCONTRADA</span><h1>Vamos encontrar um novo caminho?</h1><Link className="primary-button" to="/">Ir para o início</Link></section>; }
function Marketplace() {
  const [city, setCity] = useState('Ipaumirim'); const auth = useAuth();
  const cities = useRemote('public-catalog-cities', async signal => { const result = await requireSupabase().rpc('catalog_cities').abortSignal(signal); if (result.error) throw result.error; return result.data; });
  const cityOptions = [...new Set(['Ipaumirim', 'Lavras da Mangabeira', 'Icó', ...cities.data?.map(item => item.city) ?? []])].sort((a,b) => a.localeCompare(b,'pt-BR'));
  const main = useRef<HTMLElement>(null); const location = useLocation();
  useEffect(() => { main.current?.focus(); }, [location.pathname]);
  return <><a className="skip-link" href="#conteudo">Pular para o conteúdo</a><header className="site-header"><div className="header-inner"><Link to="/" className="brand" aria-label="Zelupia, início"><img src="/brand/zelupia.png" alt="Zelupia" width="174" height="60" /></Link><span className="header-divider" /><label className="location-select"><MapPin size={20} /><span><small>Seu cuidado em</small><select aria-label="Selecionar cidade" value={city} onChange={event => setCity(event.target.value)}>{cityOptions.map(name => <option key={name} value={name}>{name}, {cities.data?.find(item => item.city === name)?.state_code ?? 'CE'}</option>)}</select></span><ChevronDown size={15} /></label><Navigation desktop /><Link className="header-business-link" to="/painel">Sou um espaço</Link></div></header><main id="conteudo" ref={main} tabIndex={-1} className="page-shell"><div className="demo-label"><span /> Ambiente local <span className="demo-separator">·</span><span className="demo-detail">Espaços de exemplo identificados no catálogo</span></div><Suspense fallback={<div className="route-loading" role="status">Carregando sua próxima experiência…</div>}><Routes><Route path="/" element={<CatalogPage city={city} />} /><Route path="/buscar" element={<CatalogPage city={city} />} /><Route path="/entrar" element={<AuthPage key="login" mode="login" />} /><Route path="/cadastro" element={<AuthPage key="signup" mode="signup" />} /><Route path="/recuperar-acesso" element={<AuthPage key="forgot" mode="forgot" />} /><Route path="/redefinir-senha" element={<AuthPage key="reset" mode="reset" />} /><Route path="/agendamentos" element={<ProtectedRoute><AppointmentsPage /></ProtectedRoute>} /><Route path="/perfil" element={<ProtectedRoute><ProfilePage /></ProtectedRoute>} /><Route path="/cadastrar-espaco" element={<ProtectedRoute><CreateSpacePage /></ProtectedRoute>} /><Route path="/espacos/:id" element={<DetailPage />} /><Route path="*" element={<NotFound />} /></Routes></Suspense><footer className="site-footer"><span>Zelupia<span className="footer-dot">.</span><small>Cuidar de você faz bem.</small></span><div className="footer-links"><Link to="/painel">Painel do espaço</Link>{auth.access.some(item => item.is_admin) && <Link to="/admin">Administração</Link>}<small>© {new Date().getFullYear()} Zelupia</small></div></footer></main><Navigation /></>;
}
export function App() {
  const location = useLocation();
  useEffect(() => { window.scrollTo({ top: 0 }); document.title = `${location.pathname.startsWith('/admin') ? 'Administração' : location.pathname.startsWith('/painel') ? 'Meu espaço' : 'Seu próximo cuidado'} · Zelupia`; }, [location.pathname]);
  return <Routes><Route path="/admin/*" element={<ProtectedRoute admin><Suspense fallback={<div className="route-loading" role="status">Preparando a administração…</div>}><Dashboard admin /></Suspense></ProtectedRoute>} /><Route path="/painel/*" element={<ProtectedRoute><Suspense fallback={<div className="route-loading" role="status">Preparando seu painel…</div>}><Dashboard /></Suspense></ProtectedRoute>} /><Route path="*" element={<Marketplace />} /></Routes>;
}
