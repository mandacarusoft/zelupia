import { useEffect, useRef, useState } from 'react';
import { Link, NavLink, useLocation, useNavigate, useSearchParams } from 'react-router-dom';
import {
  Activity,
  ArrowLeft,
  Building2,
  CalendarDays,
  ChevronDown,
  CircleHelp,
  Clock3,
  LayoutDashboard,
  LogOut,
  Menu,
  Scissors,
  Settings2,
  ShieldCheck,
  Tags,
  UserRound,
  Users,
  X,
} from 'lucide-react';
import { useAuth } from '../auth/auth-context';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { RemoteState } from '../../components/RemoteState';
import { Overview } from './Overview';
import { AdminSpaces, AdminCustomers, AuditPage, CategoriesPage } from './PlatformPages';
import { ServicesPage, ProfessionalsPage, HoursPage, SettingsPage, MembersPage } from './SpacePages';
import { AppointmentsList } from '../booking/AppointmentsList';
import { BlockForm } from './BlockForm';

const adminItems = [
  ['', 'Visão geral', LayoutDashboard],
  ['espacos', 'Espaços', Building2],
  ['clientes', 'Clientes', Users],
  ['agenda', 'Agendamentos', CalendarDays],
  ['categorias', 'Categorias', Tags],
  ['atividade', 'Atividade', Activity],
] as const;
const spaceItems = [
  ['', 'Visão geral', LayoutDashboard],
  ['agenda', 'Agenda', CalendarDays],
  ['servicos', 'Serviços', Scissors],
  ['profissionais', 'Profissionais', Users],
  ['horarios', 'Horários', Clock3],
  ['acessos', 'Acessos da equipe', ShieldCheck],
  ['configuracoes', 'Meu espaço', Settings2],
] as const;
export function Dashboard({ admin = false }: { admin?: boolean }) {
  const auth = useAuth();
  const location = useLocation();
  const navigate = useNavigate();
  const [params, setParams] = useSearchParams();
  const [menuOpen, setMenuOpen] = useState(false);
  const [signOutError, setSignOutError] = useState('');
  const sidebar = useRef<HTMLElement>(null);
  useEffect(() => {
    if (!menuOpen) return;
    sidebar.current?.querySelector<HTMLAnchorElement>('a')?.focus();
    function keys(event: KeyboardEvent) {
      if (event.key === 'Escape') {
        setMenuOpen(false);
        return;
      }
      if (event.key !== 'Tab') return;
      const elements = sidebar.current?.querySelectorAll<HTMLElement>('a[href],button:not(:disabled)');
      if (!elements?.length) return;
      const first = elements[0];
      const last = elements[elements.length - 1];
      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault();
        last.focus();
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault();
        first.focus();
      }
    }
    document.addEventListener('keydown', keys);
    return () => document.removeEventListener('keydown', keys);
  }, [menuOpen]);
  const base = admin ? '/admin' : '/painel';
  const section = location.pathname.slice(base.length).replace(/^\//, '');
  const items = admin ? adminItems : spaceItems;
  const memberships = auth.access.filter((item) => item.establishment_id);
  const isAdmin = auth.access.some((item) => item.is_admin);
  const requestedSpace = params.get('espaco') ?? '';
  const spaces = useRemote(
    `my-spaces:${auth.session?.user.id}:${JSON.stringify(memberships)}:${isAdmin}:${admin}:${requestedSpace}`,
    async (signal) => {
      if (admin) return [];
      const ids = memberships.map((item) => item.establishment_id!);
      if (!ids.length && !isAdmin) return [];
      let query = requireSupabase()
        .from('establishments')
        .select(
          'id,name,slug,review_status,published,is_demo,city,neighborhood,category_id,description,timezone,cancellation_notice_minutes,state_code,image_path,cover_path,logo_path,created_at',
        )
        .order('name')
        .limit(100);
      if (!isAdmin) query = query.in('id', ids);
      const result = await query.abortSignal(signal);
      if (result.error) throw result.error;
      if (isAdmin && requestedSpace && !result.data.some((item) => item.id === requestedSpace)) {
        const requested = await requireSupabase()
          .from('establishments')
          .select(
            'id,name,slug,review_status,published,is_demo,city,neighborhood,category_id,description,timezone,cancellation_notice_minutes,state_code,image_path,cover_path,logo_path,created_at',
          )
          .eq('id', requestedSpace)
          .abortSignal(signal)
          .maybeSingle();
        if (requested.error) throw requested.error;
        if (requested.data) return [...result.data, requested.data];
      }
      return result.data;
    },
  );
  const selected = params.get('espaco') ?? spaces.data?.[0]?.id ?? '';
  const space = spaces.data?.find((item) => item.id === selected);
  const permission = memberships.find((item) => item.establishment_id === selected)?.permission;
  const canManage = admin || isAdmin || permission === 'owner' || permission === 'manager';
  const sectionLabel = items.find((item) => item[0] === section)?.[1] ?? 'Página não encontrada';
  async function signOut() {
    try {
      await auth.signOut();
      navigate('/entrar');
    } catch {
      setSignOutError('Não foi possível sair. Tente novamente.');
    }
  }
  let content;
  if (admin) {
    content =
      section === '' ? (
        <Overview />
      ) : section === 'espacos' ? (
        <AdminSpaces />
      ) : section === 'clientes' ? (
        <AdminCustomers />
      ) : section === 'agenda' ? (
        <AppointmentsList scope="admin" canManage />
      ) : section === 'categorias' ? (
        <CategoriesPage />
      ) : section === 'atividade' ? (
        <AuditPage />
      ) : (
        <div className="dashboard-empty">
          Página não encontrada. <Link to={base}>Voltar à visão geral</Link>
        </div>
      );
  } else if (spaces.loading || spaces.error)
    content = <RemoteState loading={spaces.loading} error={spaces.error} retry={spaces.reload} />;
  else if (!space)
    content = (
      <div className="dashboard-empty">
        <Building2 size={40} />
        <h2>Vamos colocar seu espaço na Zelupia?</h2>
        <p>
          {selected
            ? 'O espaço selecionado não está entre seus acessos.'
            : 'Cadastre seu negócio para começar a organizar serviços, profissionais e agenda.'}
        </p>
        <Link className="primary-button" to="/cadastrar-espaco">
          Cadastrar meu espaço
        </Link>
      </div>
    );
  else {
    content =
      section === '' ? (
        <Overview spaceId={space.id} />
      ) : section === 'agenda' ? (
        <>
          <AppointmentsList key={space.id} scope="space" spaceId={space.id} canManage={canManage} />
          {canManage && <BlockForm spaceId={space.id} timezone={space.timezone} />}
        </>
      ) : section === 'servicos' ? (
        <ServicesPage space={space} canManage={canManage} />
      ) : section === 'profissionais' ? (
        <ProfessionalsPage space={space} canManage={canManage} />
      ) : section === 'horarios' ? (
        <HoursPage space={space} canManage={canManage} />
      ) : section === 'configuracoes' ? (
        <SettingsPage space={space} canManage={canManage} saved={spaces.reload} />
      ) : section === 'acessos' ? (
        <MembersPage spaceId={space.id} canManage={canManage} canEdit={isAdmin || permission === 'owner'} />
      ) : (
        <div className="dashboard-empty">Página não encontrada.</div>
      );
  }
  return (
    <div className="dashboard-app">
      <a className="skip-link" href="#dashboard-content">
        Pular para o painel
      </a>
      {menuOpen && <button className="sidebar-backdrop" aria-label="Fechar menu" onClick={() => setMenuOpen(false)} />}
      <aside ref={sidebar} className={`dashboard-sidebar ${menuOpen ? 'open' : ''}`}>
        <Link to="/" className="dashboard-brand">
          <img src="/brand/zelupia.png" alt="Zelupia" />
        </Link>
        <span className="workspace-badge">
          {admin ? <ShieldCheck size={13} /> : <Building2 size={13} />}
          {admin ? 'ADMINISTRAÇÃO' : 'PAINEL DO ESPAÇO'}
        </span>
        <span className="sidebar-section">SEU DIA A DIA</span>
        <nav aria-label="Navegação do painel">
          {items.map(([path, label, Icon]) => (
            <NavLink
              key={path}
              end={!path}
              className={({ isActive }) => `dashboard-nav ${isActive ? 'active' : ''}`}
              to={`${base}${path ? `/${path}` : ''}${!admin && selected ? `?espaco=${selected}` : ''}`}
              onClick={() => setMenuOpen(false)}
            >
              <Icon size={19} />
              <span>{label}</span>
            </NavLink>
          ))}
        </nav>
        <div className="sidebar-help">
          <CircleHelp size={22} />
          <strong>Seu cuidado também é nosso.</strong>
          <p>
            {admin
              ? 'Acompanhe a operação e os próximos passos da Zelupia.'
              : 'Mantenha seu perfil, serviços e horários sempre atualizados.'}
          </p>
          <Link to="/perfil">
            Minha conta <UserRound size={14} />
          </Link>
        </div>
        <Link className="dashboard-nav" to="/">
          <ArrowLeft size={17} /> Voltar ao catálogo
        </Link>
        {isAdmin && !admin && (
          <Link className="dashboard-nav" to="/admin">
            <ShieldCheck size={17} /> Administração Zelupia
          </Link>
        )}
        <button className="dashboard-nav logout" onClick={signOut}>
          <LogOut size={17} /> Sair da conta
        </button>
      </aside>
      <div className="dashboard-workspace">
        <header className="dashboard-header">
          <button
            className="icon-button menu-toggle"
            aria-label="Abrir menu do painel"
            onClick={() => setMenuOpen(true)}
          >
            <Menu />
          </button>
          <div className="dashboard-breadcrumb">
            {admin ? 'Zelupia' : 'Meu espaço'} <span>/</span> <strong>{sectionLabel}</strong>
          </div>
          <div className="header-account">
            <span className="local-status">
              <span /> Ambiente local
            </span>
            <span className="mini-avatar">{auth.session?.user.email?.[0].toUpperCase()}</span>
            <span className="account-email">{auth.session?.user.email}</span>
          </div>
          <button
            className="icon-button mobile-close"
            aria-label="Fechar menu"
            hidden={!menuOpen}
            onClick={() => setMenuOpen(false)}
          >
            <X />
          </button>
        </header>
        <main className="dashboard-main" id="dashboard-content">
          <div className="dashboard-title-row">
            <div>
              <span className="eyebrow">{admin ? 'TUDO SOB O SEU CUIDADO' : 'SEU NEGÓCIO, SEU PRÓXIMO PASSO'}</span>
              <h1>
                {sectionLabel}
                <span>.</span>
              </h1>
              <p>
                {admin
                  ? 'Uma visão clara de quem faz parte da Zelupia.'
                  : space
                    ? `Organize os próximos bons momentos no ${space.name}.`
                    : 'Um lugar para cuidar de todos os detalhes do seu negócio.'}
              </p>
            </div>
            {!admin && spaces.data && spaces.data.length > 0 && (
              <label className="dashboard-space-select">
                <Building2 size={18} />
                <span className="sr-only">Selecionar espaço</span>
                <select value={selected} onChange={(event) => setParams({ espaco: event.target.value })}>
                  {spaces.data.map((item) => (
                    <option key={item.id} value={item.id}>
                      {item.name}
                    </option>
                  ))}
                </select>
                <ChevronDown size={14} />
              </label>
            )}
          </div>
          {space && (
            <div className={`space-status-strip ${space.review_status}`}>
              <span className={`status-badge ${space.review_status}`}>
                {space.review_status === 'approved'
                  ? 'Espaço aprovado'
                  : space.review_status === 'pending'
                    ? 'Aguardando aprovação'
                    : 'Publicação suspensa'}
              </span>
              <span>
                {space.review_status === 'approved'
                  ? 'Seu espaço já pode receber agendamentos pelo catálogo.'
                  : 'Você pode preparar seus serviços e equipe enquanto a Zelupia revisa a publicação.'}
                {space.is_demo ? ' · Espaço de exemplo' : ''}
              </span>
            </div>
          )}
          {signOutError && (
            <div className="notice error" role="alert">
              {signOutError}
            </div>
          )}
          <div key={`${base}:${section}:${selected}`}>{content}</div>
          <footer className="dashboard-footer">
            <span>Zelupia · Cuidar de você faz bem.</span>
            <span>{admin ? 'Administração da plataforma' : 'Gestão do espaço'} · Ambiente local</span>
          </footer>
        </main>
      </div>
    </div>
  );
}
