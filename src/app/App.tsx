import { lazy, Suspense, useEffect, useRef, useState, type ReactNode } from 'react';
import { Link, Route, Routes, useLocation } from 'react-router-dom';
import { Navigation } from '../components/Navigation';
import { ProtectedRoute } from '../components/ProtectedRoute';
import { SiteFooter } from '../components/SiteFooter';
import { SiteHeader } from '../components/SiteHeader';
import { CatalogPage } from '../features/catalog/CatalogPage';
import { useAuth } from '../features/auth/auth-context';
import { useRemote } from '../lib/useRemote';
import { requireSupabase } from '../lib/supabase';
import { DEFAULT_STATE, loadSavedCity, mergeCities, saveCity } from '../lib/cities';

const Dashboard = lazy(() =>
  import('../features/dashboard/Dashboard').then((module) => ({ default: module.Dashboard })),
);
const AuthPage = lazy(() => import('../features/auth/AuthPage').then((module) => ({ default: module.AuthPage })));
const ProfilePage = lazy(() =>
  import('../features/account/ProfilePage').then((module) => ({ default: module.ProfilePage })),
);
const MfaChallengePage = lazy(() =>
  import('../features/auth/MfaChallengePage').then((module) => ({ default: module.MfaChallengePage })),
);
const FirstAccessPage = lazy(() =>
  import('../features/auth/FirstAccessPage').then((module) => ({ default: module.FirstAccessPage })),
);
const CreateSpacePage = lazy(() =>
  import('../features/account/CreateSpacePage').then((module) => ({ default: module.CreateSpacePage })),
);
const AppointmentsPage = lazy(() =>
  import('../features/booking/AppointmentsList').then((module) => ({ default: module.AppointmentsPage })),
);
const TermsPage = lazy(() => import('../features/legal/LegalPages').then((module) => ({ default: module.TermsPage })));
const PrivacyPage = lazy(() =>
  import('../features/legal/LegalPages').then((module) => ({ default: module.PrivacyPage })),
);
const DetailPage = lazy(() =>
  import('../features/catalog/DetailPage').then((module) => ({ default: module.DetailPage })),
);

function NotFound() {
  return (
    <section className="future-page">
      <span className="eyebrow">PÁGINA NÃO ENCONTRADA</span>
      <h1>Vamos encontrar um novo caminho?</h1>
      <Link className="primary-button" to="/">
        Ir para o início
      </Link>
    </section>
  );
}

function Loading({ children }: { children: ReactNode }) {
  return (
    <div className="route-loading" role="status">
      {children}
    </div>
  );
}

function useCityChoice() {
  const [city, setCity] = useState(loadSavedCity);
  const remote = useRemote('public-catalog-cities', async (signal) => {
    const result = await requireSupabase().rpc('catalog_cities').abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
  const options = mergeCities(remote.data);
  // Uma cidade salva que saiu do catálogo continua selecionável, sem quebrar o <select>.
  if (!options.some((option) => option.city === city)) options.unshift({ city, state_code: DEFAULT_STATE });
  const stateCode = options.find((option) => option.city === city)?.state_code ?? DEFAULT_STATE;
  const choose = (next: string) => {
    setCity(next);
    saveCity(next);
  };
  return { city, stateCode, options, choose };
}

function Marketplace() {
  const auth = useAuth();
  const { city, stateCode, options, choose } = useCityChoice();
  const main = useRef<HTMLElement>(null);
  const location = useLocation();
  useEffect(() => {
    main.current?.focus();
  }, [location.pathname]);

  return (
    <div className="app-frame">
      <a className="skip-link" href="#conteudo">
        Pular para o conteúdo
      </a>
      {/* No celular, só esta área rola; o menu de baixo fica parado fora dela. */}
      <div className="app-scroll" data-app-scroll>
        <SiteHeader city={city} cities={options} onCityChange={choose} />
        <main id="conteudo" ref={main} tabIndex={-1} className="page-shell">
          {import.meta.env.DEV && (
            <div className="demo-label">
              <span /> Ambiente local <span className="demo-separator">·</span>
              <span className="demo-detail">Espaços de exemplo identificados no catálogo</span>
            </div>
          )}
          <Suspense fallback={<Loading>Carregando sua próxima experiência…</Loading>}>
            <Routes>
              <Route path="/" element={<CatalogPage key="inicio" city={city} stateCode={stateCode} />} />
              <Route
                path="/buscar"
                element={<CatalogPage key="buscar" city={city} stateCode={stateCode} searchMode />}
              />
              <Route path="/entrar" element={<AuthPage key="login" mode="login" />} />
              <Route path="/cadastro" element={<AuthPage key="signup" mode="signup" />} />
              <Route path="/recuperar-acesso" element={<AuthPage key="forgot" mode="forgot" />} />
              <Route path="/redefinir-senha" element={<AuthPage key="reset" mode="reset" />} />
              <Route
                path="/agendamentos"
                element={
                  <ProtectedRoute>
                    <AppointmentsPage />
                  </ProtectedRoute>
                }
              />
              <Route
                path="/perfil"
                element={
                  <ProtectedRoute>
                    <ProfilePage />
                  </ProtectedRoute>
                }
              />
              <Route
                path="/cadastrar-espaco"
                element={
                  <ProtectedRoute>
                    <CreateSpacePage />
                  </ProtectedRoute>
                }
              />
              <Route
                path="/verificacao"
                element={
                  <ProtectedRoute>
                    <MfaChallengePage />
                  </ProtectedRoute>
                }
              />
              <Route
                path="/primeiro-acesso"
                element={
                  <ProtectedRoute>
                    <FirstAccessPage />
                  </ProtectedRoute>
                }
              />
              <Route path="/espacos/:id" element={<DetailPage />} />
              <Route path="/termos" element={<TermsPage />} />
              <Route path="/privacidade" element={<PrivacyPage />} />
              <Route path="*" element={<NotFound />} />
            </Routes>
          </Suspense>
          <SiteFooter isAdmin={auth.access.some((item) => item.is_admin)} />
        </main>
      </div>
      <Navigation />
    </div>
  );
}

function pageTitle(pathname: string) {
  if (pathname.startsWith('/admin')) return 'Administração';
  if (pathname.startsWith('/painel')) return 'Meu espaço';
  return 'Seu próximo cuidado';
}

export function App() {
  const location = useLocation();
  useEffect(() => {
    window.scrollTo({ top: 0 });
    document.querySelector('[data-app-scroll]')?.scrollTo({ top: 0 });
    document.title = `${pageTitle(location.pathname)} · Zelupia`;
  }, [location.pathname]);

  return (
    <Routes>
      <Route
        path="/admin/*"
        element={
          <ProtectedRoute admin>
            <Suspense fallback={<Loading>Preparando a administração…</Loading>}>
              <Dashboard admin />
            </Suspense>
          </ProtectedRoute>
        }
      />
      <Route
        path="/painel/*"
        element={
          <ProtectedRoute>
            <Suspense fallback={<Loading>Preparando seu painel…</Loading>}>
              <Dashboard />
            </Suspense>
          </ProtectedRoute>
        }
      />
      <Route path="*" element={<Marketplace />} />
    </Routes>
  );
}
