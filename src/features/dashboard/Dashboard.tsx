import { useEffect, useRef, useState } from 'react';
import { Link, Navigate, NavLink, useLocation, useNavigate, useSearchParams } from 'react-router-dom';
import {
  Activity,
  ArrowLeft,
  Banknote,
  Building2,
  CalendarCheck,
  CalendarDays,
  ChevronDown,
  CreditCard,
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
  Wallet,
  X,
} from 'lucide-react';
import { useAuth } from '../auth/auth-context';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { RemoteState } from '../../components/RemoteState';
import { Overview } from './Overview';
import { AdminSpaces, AdminCustomers, AuditPage, CategoriesPage } from './PlatformPages';
import { ServicesPage, ProfessionalsPage, HoursPage, SettingsPage } from './SpacePages';
import { TeamPage } from './TeamPage';
import { PaymentSettingsPage } from '../payments/PaymentSettingsPage';
import { PaymentMethodsPage } from '../payments/PaymentMethodsPage';
import { AppointmentsList } from '../booking/AppointmentsList';
import { BlockForm } from './BlockForm';
import { AdminBilling } from './AdminBilling';
import { AdminPayments } from './AdminPayments';
import { BillingBanner } from '../billing/BillingBanner';
import { SubscriptionPage } from '../billing/SubscriptionPage';
import { useSpaceBilling } from '../billing/useSpaceBilling';
import { avatarUrl, publicImageUrl } from '../../lib/images';
import { TeamNotices } from '../notifications/TeamNotices';

const adminItems = [
  ['', 'Visão geral', LayoutDashboard],
  ['espacos', 'Espaços', Building2],
  ['assinaturas', 'Assinaturas', CreditCard],
  ['pagamentos', 'Pagamentos dos clientes', Wallet],
  ['clientes', 'Clientes', Users],
  ['agenda', 'Agendamentos', CalendarDays],
  ['categorias', 'Categorias', Tags],
  ['atividade', 'Atividade', Activity],
] as const;
type NavItem = readonly [string, string, typeof LayoutDashboard];
const personalItems: NavItem[] = [
  ['minha-agenda', 'Minha agenda', CalendarCheck],
  ['meus-horarios', 'Meus horários', Clock3],
];
const ALL_SPACES = 'todos';
const staffItems: NavItem[] = [['', 'Visão geral', LayoutDashboard], ...personalItems];
const spaceItems = [
  ['', 'Visão geral', LayoutDashboard],
  ['agenda', 'Agenda', CalendarDays],
  ['servicos', 'Serviços', Scissors],
  ['profissionais', 'Profissionais', Users],
  ['horarios', 'Horários', Clock3],
  ['acessos', 'Acessos da equipe', ShieldCheck],
  ['configuracoes', 'Meu espaço', Settings2],
  ['formas-pagamento', 'Formas de pagamento', Banknote],
  ['cobranca', 'Cobrança', Wallet],
  ['assinatura', 'Assinatura', CreditCard],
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
  const work = useRemote(`my-work:${auth.session?.user.id}:${auth.access.length}`, async (signal) => {
    if (admin) return [];
    const result = await requireSupabase().rpc('my_work').abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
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
          'id,name,slug,review_status,published,is_demo,city,neighborhood,category_id,description,timezone,cancellation_notice_minutes,state_code,image_path,cover_path,logo_path,created_at,postal_code,ibge_code,street,street_number,payment_methods',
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
            'id,name,slug,review_status,published,is_demo,city,neighborhood,category_id,description,timezone,cancellation_notice_minutes,state_code,image_path,cover_path,logo_path,created_at,postal_code,ibge_code,street,street_number,payment_methods',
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
  // Dono (ou administração) controla o espaço; funcionário só vê o que é dele.
  const isOwner = admin || isAdmin || permission === 'owner';
  const myProfessional = work.data?.find((item) => item.establishment_id === selected)?.professional_id ?? null;
  // Foto no topo do painel: a de Profissionais deste espaço, senão a de outro espaço onde atende,
  // senão a foto do perfil da conta; sem nenhuma, a inicial do e-mail.
  const profileAvatar = useRemote(`my-avatar:${auth.session?.user.id}`, async (signal) => {
    if (!auth.session) return null;
    const result = await requireSupabase()
      .from('profiles')
      .select('avatar_path')
      .eq('id', auth.session.user.id)
      .abortSignal(signal)
      .maybeSingle();
    if (result.error) return null;
    return result.data?.avatar_path ?? null;
  });
  const myPhoto =
    publicImageUrl(
      work.data?.find((item) => item.establishment_id === selected && item.professional_photo)?.professional_photo ??
        work.data?.find((item) => item.professional_photo)?.professional_photo,
    ) ?? avatarUrl(profileAvatar.data);
  // Quem atende em mais de um espaço pode ver a agenda de todos juntos ("Todos os meus espaços").
  const myLinks = (work.data ?? []).filter((item) => item.professional_id);
  const canSeeAll = !admin && new Set(myLinks.map((item) => item.establishment_id)).size >= 2;
  const allMine = canSeeAll && selected === ALL_SPACES;
  // Em "Todos os meus espaços" o menu continua completo; os demais itens abrem o primeiro espaço.
  const fallbackSpace = myLinks[0]?.establishment_id ?? '';
  const fallbackOwner =
    isAdmin || memberships.find((item) => item.establishment_id === fallbackSpace)?.permission === 'owner';
  // PIX dos clientes só aparece para o dono quando a administração liberou o espaço.
  const menuSpace = allMine ? fallbackSpace : selected;
  const paymentsAllowed = useRemote(`payments-allowed:${auth.session?.user.id}:${menuSpace}`, async (signal) => {
    if (admin || !menuSpace || menuSpace === ALL_SPACES) return false;
    const result = await requireSupabase().rpc('space_payments_allowed', { p_space: menuSpace }).abortSignal(signal);
    if (result.error) return false;
    return Boolean(result.data);
  });
  const allItems: NavItem[] = admin
    ? [...adminItems]
    : allMine
      ? fallbackOwner
        ? [...spaceItems, ...personalItems]
        : staffItems
      : isOwner
        ? [...spaceItems, ...(myProfessional ? personalItems : [])]
        : staffItems;
  const items = allItems.filter(([path]) => admin || path !== 'cobranca' || paymentsAllowed.data === true);
  const billing = useSpaceBilling(admin || !isOwner ? undefined : space?.id, auth.session?.user.id);
  // Teste/assinatura vencidos: painel só para consulta (a administração continua editando).
  const billingBlocked = Boolean(billing.data?.blocked) && !isAdmin;
  const canManage = isOwner && !billingBlocked;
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
      ) : section === 'assinaturas' ? (
        <AdminBilling />
      ) : section === 'pagamentos' ? (
        <AdminPayments />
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
  } else if (allMine)
    // "Todos os meus espaços" só tem a agenda: qualquer outra seção leva direto para ela.
    content =
      section === 'minha-agenda' ? (
        <AppointmentsList key="all-spaces" scope="work" canManage={false} />
      ) : (
        <Navigate to={`/painel/minha-agenda?espaco=${ALL_SPACES}`} replace />
      );
  else if (spaces.loading || spaces.error)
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
  else if (section === 'minha-agenda' || section === 'meus-horarios')
    content = !myProfessional ? (
      <div className="dashboard-empty">
        <CalendarCheck size={36} />
        <h2>Seu acesso ainda não está ligado a um profissional.</h2>
        <p>Peça ao dono do espaço para ligar seu e-mail ao seu cadastro em Profissionais.</p>
      </div>
    ) : section === 'minha-agenda' ? (
      <AppointmentsList
        key={`${space.id}:${myProfessional}`}
        scope="space"
        spaceId={space.id}
        professionalId={myProfessional}
        canManage={canManage}
      />
    ) : (
      <HoursPage space={space} canManage={false} onlyProfessional={myProfessional} />
    );
  else if (!isOwner && section !== '')
    content = (
      <div className="dashboard-empty">
        <ShieldCheck size={36} />
        <h2>Esta área é do dono do espaço.</h2>
        <p>Se precisar mudar algo, fale com o responsável pelo {space.name}.</p>
        <Link className="primary-button" to={`/painel/minha-agenda?espaco=${space.id}`}>
          Ver minha agenda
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
      ) : section === 'formas-pagamento' ? (
        <PaymentMethodsPage key={space.id} space={space} canManage={canManage} saved={spaces.reload} />
      ) : section === 'cobranca' ? (
        paymentsAllowed.data === true ? (
          <PaymentSettingsPage spaceId={space.id} canManage={canManage} />
        ) : paymentsAllowed.loading ? null : (
          <div className="dashboard-empty">O pagamento pelo PIX ainda não está disponível para este espaço.</div>
        )
      ) : section === 'assinatura' ? (
        <SubscriptionPage billing={billing} space={space} />
      ) : section === 'acessos' ? (
        <TeamPage spaceId={space.id} canEdit={canManage} isOwner={isOwner} />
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
          {admin ? 'ADMINISTRAÇÃO' : isOwner ? 'PAINEL DO ESPAÇO' : 'ÁREA DA EQUIPE'}
        </span>
        <span className="sidebar-section">SEU DIA A DIA</span>
        <nav aria-label="Navegação do painel">
          {items.map(([path, label, Icon]) => (
            <NavLink
              key={path}
              end={!path}
              className={({ isActive }) => `dashboard-nav ${isActive ? 'active' : ''}`}
              to={`${base}${path ? `/${path}` : ''}${!admin && selected ? `?espaco=${allMine && path !== 'minha-agenda' ? fallbackSpace : selected}` : ''}`}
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
        <div className="sidebar-bottom">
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
        </div>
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
            {!admin && <TeamNotices />}
            <span className="local-status">
              <span /> Ambiente local
            </span>
            {myPhoto ? (
              <span className="mini-avatar header-avatar-photo">
                <img src={myPhoto} alt="" />
              </span>
            ) : (
              <span className="mini-avatar">{auth.session?.user.email?.[0].toUpperCase()}</span>
            )}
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
              <span className="eyebrow">
                {admin ? 'TUDO SOB O SEU CUIDADO' : isOwner ? 'SEU NEGÓCIO, SEU PRÓXIMO PASSO' : 'SEU DIA DE TRABALHO'}
              </span>
              <h1>
                {sectionLabel}
                <span>.</span>
              </h1>
              <p>
                {admin
                  ? 'Uma visão clara de quem faz parte da Zelupia.'
                  : allMine
                    ? 'Seus atendimentos em todos os espaços onde você trabalha.'
                    : space
                      ? `Organize os próximos bons momentos no ${space.name}.`
                      : 'Um lugar para cuidar de todos os detalhes do seu negócio.'}
              </p>
            </div>
            {!admin && spaces.data && spaces.data.length > 0 && (
              <label className="dashboard-space-select">
                <Building2 size={18} />
                <span className="sr-only">Selecionar espaço</span>
                <select
                  value={selected}
                  onChange={(event) =>
                    event.target.value === ALL_SPACES
                      ? navigate(`/painel/minha-agenda?espaco=${ALL_SPACES}`)
                      : setParams({ espaco: event.target.value })
                  }
                >
                  {canSeeAll && <option value={ALL_SPACES}>Todos os meus espaços</option>}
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
          {space && isOwner && (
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
          {space && billing.data && section !== 'assinatura' && (
            <BillingBanner billing={billing.data} spaceId={space.id} />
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
