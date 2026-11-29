import { useState } from 'react';
import { Activity, Building2, CalendarCheck2, CheckCircle2, Coins, Scissors, Users } from 'lucide-react';
import { Link } from 'react-router-dom';
import { useAuth } from '../auth/auth-context';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { localDay, addDays } from '../../lib/dates';
import { money } from '../catalog/catalog';
import { RemoteState } from '../../components/RemoteState';

type Metrics = {
  own?: boolean;
  spaces: number;
  pending_spaces: number;
  customers: number;
  services: number;
  professionals: number;
  appointments: number;
  confirmed: number;
  completed: number;
  cancelled: number;
  booked_cents: number;
  completed_cents: number;
  daily: { date: string; count: number }[];
};
export function Overview({ spaceId = null }: { spaceId?: string | null }) {
  const auth = useAuth();
  const [period, setPeriod] = useState('30');
  const to = localDay();
  const from = addDays(to, 1 - Number(period));
  const overview = useRemote(`overview:${auth.session?.user.id}:${spaceId}:${from}:${to}`, async (signal) => {
    const result = await requireSupabase()
      .rpc('dashboard_metrics', { p_space: spaceId!, p_from: from, p_to: to })
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data as unknown as Metrics;
  });
  const data = overview.data;
  const cards = data
    ? [
        data.own
          ? {
              label: 'Seus atendimentos concluídos',
              value: data.completed,
              detail: 'Somente os seus, no período',
              icon: CalendarCheck2,
              color: 'purple',
            }
          : {
              label: spaceId ? 'Profissionais ativos' : 'Espaços cadastrados',
              value: spaceId ? data.professionals : data.spaces,
              detail: spaceId ? 'Sua equipe disponível' : `${data.pending_spaces} aguardando aprovação`,
              icon: spaceId ? Users : Building2,
              color: 'purple',
            },
        {
          label: data.own ? 'Seus agendamentos no período' : 'Agendamentos no período',
          value: data.appointments,
          detail: `${data.confirmed} confirmados · ${data.cancelled} cancelados`,
          icon: CalendarCheck2,
          color: 'mint',
        },
        {
          label: spaceId ? 'Clientes atendidos/agendados' : 'Clientes cadastrados',
          value: data.customers,
          detail: spaceId ? 'Clientes únicos no período' : 'Perfis criados na plataforma',
          icon: Users,
          color: 'peach',
        },
        {
          label: 'Volume de serviços agendados',
          value: money(data.booked_cents),
          detail: 'Confirmados + concluídos, sem pagamentos online',
          icon: Coins,
          color: 'blue',
        },
      ]
    : [];
  const max = Math.max(1, ...(data?.daily.map((day) => day.count) ?? []));
  return (
    <>
      <div className="overview-toolbar">
        <span>
          <span className="data-dot" /> Dados do banco local · exemplos incluídos quando existentes
        </span>
        <label>
          Período
          <select value={period} onChange={(event) => setPeriod(event.target.value)}>
            <option value="7">Últimos 7 dias</option>
            <option value="30">Últimos 30 dias</option>
            <option value="90">Últimos 90 dias</option>
          </select>
        </label>
      </div>
      <RemoteState loading={overview.loading} error={overview.error} retry={overview.reload} />
      {data && (
        <>
          <div className="metric-grid">
            {cards.map((card) => (
              <article className="metric-card" key={card.label}>
                <div className="metric-top">
                  <span>{card.label}</span>
                  <span className={`metric-icon ${card.color}`}>
                    <card.icon size={19} />
                  </span>
                </div>
                <strong>{card.value.toLocaleString('pt-BR')}</strong>
                <small>{card.detail}</small>
              </article>
            ))}
          </div>
          <div className="overview-columns">
            <section className="surface chart-panel">
              <div className="panel-heading">
                <div>
                  <h2>O ritmo dos seus cuidados</h2>
                  <p>Agendamentos por data do atendimento</p>
                </div>
                <Activity size={19} />
              </div>
              <div className="chart-summary">
                <strong>{data.appointments}</strong>
                <span>agendamentos no período selecionado</span>
              </div>
              <div
                className="bar-chart"
                role="img"
                aria-label={`Gráfico dos últimos ${period} dias: ${data.daily.map((day) => `${day.date}: ${day.count}`).join('; ')}`}
              >
                <div className="chart-grid">
                  <span>{max}</span>
                  <span>{Math.ceil(max / 2)}</span>
                  <span>0</span>
                </div>
                <div className="chart-bars">
                  {data.daily.map((day) => (
                    <div className="chart-column" key={day.date} title={`${day.date}: ${day.count} agendamentos`}>
                      <span style={{ height: `${Math.max(day.count ? 3 : 0, (day.count / max) * 100)}%` }} />
                    </div>
                  ))}
                </div>
              </div>
              <div className="chart-axis">
                <span>{from.split('-').reverse().join('/')}</span>
                <span>{to.split('-').reverse().join('/')}</span>
              </div>
            </section>
            <section className="surface completion-panel">
              <div className="panel-heading">
                <div>
                  <h2>Em cada etapa</h2>
                  <p>Do próximo cuidado ao atendimento concluído</p>
                </div>
              </div>
              <div
                className="completion-ring"
                style={{
                  background: `conic-gradient(#6638d9 ${data.appointments ? (data.completed / data.appointments) * 360 : 0}deg, #f0eaf8 0deg)`,
                }}
              >
                <span>
                  <strong>{data.appointments ? Math.round((data.completed / data.appointments) * 100) : 0}%</strong>
                  <small>concluídos</small>
                </span>
              </div>
              <div className="status-totals">
                <span>
                  <i className="dot purple" />
                  Confirmados<strong>{data.confirmed}</strong>
                </span>
                <span>
                  <i className="dot mint" />
                  Concluídos<strong>{data.completed}</strong>
                </span>
                <span>
                  <i className="dot gray" />
                  Cancelados<strong>{data.cancelled}</strong>
                </span>
              </div>
            </section>
          </div>
          <div className="overview-bottom">
            <section className="surface quick-panel">
              <span className="eyebrow">PRÓXIMOS PASSOS</span>
              <h2>Um bom dia começa com organização.</h2>
              <p>
                {spaceId
                  ? 'Confira seus atendimentos, atualize os serviços e mantenha sua equipe preparada.'
                  : 'Revise novos espaços e acompanhe o crescimento da sua comunidade de cuidado.'}
              </p>
              <div className="quick-links">
                <Link to={spaceId ? `/painel/agenda?espaco=${spaceId}` : '/admin/espacos'}>
                  <CalendarCheck2 size={18} />
                  {spaceId ? 'Abrir agenda' : 'Revisar espaços'}
                </Link>
                <Link to={spaceId ? `/painel/servicos?espaco=${spaceId}` : '/admin/clientes'}>
                  <Scissors size={18} />
                  {spaceId ? 'Gerenciar serviços' : 'Ver clientes'}
                </Link>
              </div>
            </section>
            <section className="surface result-panel">
              <span className="result-icon">
                <CheckCircle2 size={24} />
              </span>
              <div>
                <h2>Serviços concluídos</h2>
                <strong>{money(data.completed_cents)}</strong>
                <p>
                  Valor dos atendimentos marcados como concluídos no período. Não representa pagamento recebido pela
                  Zelupia.
                </p>
              </div>
            </section>
          </div>
        </>
      )}
    </>
  );
}
