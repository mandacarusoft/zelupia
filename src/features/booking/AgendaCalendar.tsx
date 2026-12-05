import { useMemo, useState } from 'react';
import { ChevronLeft, ChevronRight, MessageCircle } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { useAuth } from '../auth/auth-context';
import { RemoteState } from '../../components/RemoteState';
import { displayTime, localDay } from '../../lib/dates';
import { whatsappLink } from '../../lib/whatsapp';
import { formatPhone } from '../../lib/masks';
import type { Database } from '../../types/database';

type Appointment = Database['public']['Functions']['list_appointments']['Returns'][number];
type Scope = 'admin' | 'space' | 'customer' | 'work';

const WEEKDAYS = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];
const MONTHS = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

function iso(year: number, month: number, day: number) {
  return `${year}-${String(month + 1).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
}

/** Calendário do mês com os atendimentos de cada dia; tocar no dia mostra os detalhes. */
export function AgendaCalendar({
  scope,
  spaceId,
  professionalId,
  status,
  showSpace,
  revision = 0,
}: {
  scope: Scope;
  spaceId: string | null;
  professionalId: string | null;
  status: string;
  showSpace: boolean;
  /** Muda ao tocar em "Atualizar": busca de novo sem perder o mês aberto. */
  revision?: number;
}) {
  const auth = useAuth();
  const today = localDay();
  const [cursor, setCursor] = useState(() => ({
    year: Number(today.slice(0, 4)),
    month: Number(today.slice(5, 7)) - 1,
  }));
  const [selected, setSelected] = useState(today);
  const daysInMonth = new Date(Date.UTC(cursor.year, cursor.month + 1, 0)).getUTCDate();
  const firstWeekday = new Date(Date.UTC(cursor.year, cursor.month, 1)).getUTCDay();
  const from = iso(cursor.year, cursor.month, 1);
  const to = iso(cursor.year, cursor.month, daysInMonth);

  const data = useRemote(
    `agenda-calendar:${auth.session?.user.id}:${scope}:${spaceId}:${professionalId}:${status}:${from}:${revision}`,
    async (signal) => {
      // A lista do banco vem em páginas de 50: junta o mês inteiro (até 1.000 atendimentos).
      const rows: Appointment[] = [];
      for (let page = 0; page < 20; page++) {
        const result = await requireSupabase()
          .rpc('list_appointments', {
            p_scope: scope,
            p_space: spaceId!,
            p_from: from,
            p_to: to,
            p_status: status,
            p_limit: 50,
            p_offset: page * 50,
            ...(professionalId ? { p_professional: professionalId } : {}),
          })
          .abortSignal(signal);
        if (result.error) throw result.error;
        rows.push(...result.data);
        if (rows.length >= Number(result.data[0]?.total_count ?? 0) || result.data.length < 50) break;
      }
      return rows;
    },
  );

  const byDay = useMemo(() => {
    const map = new Map<string, Appointment[]>();
    for (const item of data.data ?? []) {
      const day = localDay(new Date(item.starts_at), item.timezone);
      map.set(day, [...(map.get(day) ?? []), item]);
    }
    for (const list of map.values()) list.sort((a, b) => a.starts_at.localeCompare(b.starts_at));
    return map;
  }, [data.data]);

  function move(delta: number) {
    const date = new Date(Date.UTC(cursor.year, cursor.month + delta, 1));
    setCursor({ year: date.getUTCFullYear(), month: date.getUTCMonth() });
    setSelected(iso(date.getUTCFullYear(), date.getUTCMonth(), 1));
  }
  const dayItems = byDay.get(selected) ?? [];
  const label = (item: Appointment) =>
    item.kind === 'block' ? 'Bloqueio' : `${item.service_name ?? 'Serviço'} · ${item.customer_name}`;

  return (
    <section className="agenda-calendar">
      <div className="calendar-header">
        <button className="icon-button" aria-label="Mês anterior" onClick={() => move(-1)}>
          <ChevronLeft size={20} />
        </button>
        <h3>
          {MONTHS[cursor.month]} de {cursor.year}
        </h3>
        <button className="icon-button" aria-label="Próximo mês" onClick={() => move(1)}>
          <ChevronRight size={20} />
        </button>
        <button
          className="text-button"
          onClick={() => {
            setCursor({ year: Number(today.slice(0, 4)), month: Number(today.slice(5, 7)) - 1 });
            setSelected(today);
          }}
        >
          Hoje
        </button>
      </div>
      <RemoteState loading={data.loading} error={data.error} retry={data.reload} />
      <div className="calendar-grid" role="grid" aria-label={`Agenda de ${MONTHS[cursor.month]}`}>
        {WEEKDAYS.map((name) => (
          <span key={name} className="calendar-weekday" role="columnheader">
            {name}
          </span>
        ))}
        {Array.from({ length: firstWeekday }, (_, index) => (
          <span key={`empty-${index}`} className="calendar-cell empty" aria-hidden="true" />
        ))}
        {Array.from({ length: daysInMonth }, (_, index) => {
          const day = iso(cursor.year, cursor.month, index + 1);
          const items = (byDay.get(day) ?? []).filter((item) => item.status !== 'cancelled');
          return (
            <button
              key={day}
              role="gridcell"
              className={`calendar-cell${day === selected ? ' selected' : ''}${day === today ? ' today' : ''}`}
              aria-label={`${index + 1} de ${MONTHS[cursor.month]}: ${items.length} atendimento(s)`}
              onClick={() => setSelected(day)}
            >
              <span className="calendar-day">{index + 1}</span>
              {items.slice(0, 3).map((item) => (
                <span
                  key={item.id}
                  className={`calendar-chip ${item.kind}${item.payment_status === 'pending' ? ' pending' : ''}`}
                >
                  {displayTime(item.starts_at, item.timezone)} {label(item)}
                </span>
              ))}
              {items.length > 3 && <span className="calendar-more">+{items.length - 3}</span>}
              {items.length > 0 && <span className="calendar-count">{items.length}</span>}
            </button>
          );
        })}
      </div>
      <div className="calendar-day-list">
        <h4>
          {Number(selected.slice(8, 10))} de {MONTHS[Number(selected.slice(5, 7)) - 1]}
          {dayItems.length ? ` · ${dayItems.length} atendimento(s)` : ''}
        </h4>
        {!dayItems.length && <p className="field-caption">Nenhum atendimento neste dia.</p>}
        {dayItems.map((item) => {
          const whats = item.kind === 'appointment' ? whatsappLink(item.customer_phone) : null;
          return (
            <article key={item.id} className={`calendar-item${item.status === 'cancelled' ? ' cancelled' : ''}`}>
              <strong className="calendar-item-time">
                {displayTime(item.starts_at, item.timezone)}–{displayTime(item.ends_at, item.timezone)}
              </strong>
              <div>
                <strong>{item.kind === 'block' ? 'Bloqueio de agenda' : item.service_name}</strong>
                <small>
                  {showSpace ? `${item.space_name} · ` : ''}
                  {item.professional_name}
                  {item.kind === 'appointment' ? ` · ${item.customer_name}` : ''}
                  {item.customer_phone && item.kind === 'appointment' ? ` · ${formatPhone(item.customer_phone)}` : ''}
                </small>
                <span className="badge-row">
                  {item.status === 'cancelled' && <span className="status-badge cancelled">Cancelado</span>}
                  {item.status === 'completed' && <span className="status-badge completed">Concluído</span>}
                  {item.status !== 'cancelled' && item.rescheduled_at && (
                    <span className="status-badge rescheduled">Remarcado</span>
                  )}
                  {item.status !== 'cancelled' && item.payment_status === 'pending' && (
                    <span className="status-badge pending">Aguardando pagamento</span>
                  )}
                  {item.payment_status === 'paid' && <span className="status-badge approved">PIX pago</span>}
                </span>
              </div>
              {whats && (
                <a
                  className="whatsapp-link"
                  href={whats}
                  target="_blank"
                  rel="noreferrer"
                  aria-label={`WhatsApp de ${item.customer_name}`}
                >
                  <MessageCircle size={15} />
                </a>
              )}
            </article>
          );
        })}
      </div>
    </section>
  );
}
