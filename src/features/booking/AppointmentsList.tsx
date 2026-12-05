import { useState, type FormEvent } from 'react';
import { Link } from 'react-router-dom';
import {
  CalendarDays,
  CalendarClock,
  Check,
  ChevronLeft,
  ChevronRight,
  List,
  CalendarRange,
  MessageCircle,
  QrCode,
  RefreshCw,
  X,
} from 'lucide-react';
import type { Database } from '../../types/database';
import { requireSupabase } from '../../lib/supabase';
import { useAuth } from '../auth/auth-context';
import { useRemote } from '../../lib/useRemote';
import { addDays, displayDate, displayTime, localDay } from '../../lib/dates';
import { friendlyError } from '../../lib/errors';
import { money } from '../catalog/catalog';
import { RemoteState } from '../../components/RemoteState';
import { whatsappLink } from '../../lib/whatsapp';
import { PaymentBox, type PayableAppointment } from '../payments/PaymentBox';
import { useBookingPayment } from '../payments/useBookingPayment';
import { AgendaCalendar } from './AgendaCalendar';
import { formatPhone } from '../../lib/masks';
import { acceptedMethods, paymentMethodLabel } from '../../lib/payment-methods';

type Appointment = Database['public']['Functions']['list_appointments']['Returns'][number];
/** Explica a etiqueta "Remarcado": quem remarcou e qual era o horário original. */
function rescheduledTitle(item: Appointment, customer: boolean) {
  const who = item.rescheduled_by === 'customer' ? (customer ? 'por você' : 'pelo cliente') : 'pelo espaço';
  const original = item.original_starts_at
    ? ` Horário original: ${displayDate(item.original_starts_at, item.timezone)}.`
    : '';
  return `Remarcado ${who}.${original}`;
}

/** Sugestões rápidas de motivo quando o espaço cancela. */
const CANCEL_REASONS = ['Profissional indisponível', 'Espaço fechado nesse dia', 'Imprevisto no espaço'];

/** Mensagem pronta para o espaço avisar o cliente pelo WhatsApp. */
function notifyMessage(n: {
  item: Appointment;
  kind: 'cancelled' | 'rescheduled';
  reason?: string;
  startsAt?: string;
}) {
  const { item } = n;
  const first = item.customer_name.split(' ')[0];
  const when = displayDate(item.starts_at, item.timezone);
  if (n.kind === 'cancelled')
    return `Olá, ${first}! Aqui é do ${item.space_name}. Infelizmente precisamos cancelar seu horário de ${item.service_name} em ${when}${n.reason ? ` (${n.reason})` : ''}. Quer remarcar para outro dia?`;
  return `Olá, ${first}! Aqui é do ${item.space_name}. Seu horário de ${item.service_name} foi remarcado de ${when} para ${displayDate(n.startsAt!, item.timezone)}. Qualquer dúvida, é só chamar!`;
}
const statusLabels: Record<string, string> = {
  confirmed: 'Confirmado',
  completed: 'Concluído',
  cancelled: 'Cancelado',
};
function Reschedule({ item, close, done }: { item: Appointment; close: () => void; done: (startsAt: string) => void }) {
  const [day, setDay] = useState(localDay(new Date(), item.timezone));
  const [slot, setSlot] = useState('');
  const [key, setKey] = useState(crypto.randomUUID());
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const data = useRemote(`reschedule:${item.id}:${day}`, async (signal) => {
    const [slots, service] = await Promise.all([
      requireSupabase()
        .rpc('available_slots', { p_professional: item.professional_id, p_service: item.service_id, p_day: day })
        .abortSignal(signal),
      requireSupabase()
        .from('services')
        .select('price_cents,duration_minutes,buffer_minutes')
        .eq('id', item.service_id)
        .abortSignal(signal)
        .single(),
    ]);
    if (slots.error || service.error) throw slots.error ?? service.error;
    return { slots: slots.data, service: service.data };
  });
  async function submit(event: FormEvent) {
    event.preventDefault();
    if (busy || !slot) return;
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().rpc('reschedule_appointment', {
        p_id: item.id,
        p_starts_at: slot,
        p_key: key,
        p_expected_price: data.data!.service.price_cents,
        p_expected_duration: data.data!.service.duration_minutes + data.data!.service.buffer_minutes,
      });
      if (result.error) throw result.error;
      done(slot);
    } catch (cause) {
      setError(friendlyError(cause));
      data.reload();
    } finally {
      setBusy(false);
    }
  }
  return (
    <form className="reschedule-form app-form" onSubmit={submit}>
      <div className="inline-heading">
        <strong>Escolha o novo horário</strong>
        <button className="icon-button" type="button" aria-label="Fechar remarcação" onClick={close}>
          <X size={17} />
        </button>
      </div>
      <label>
        Nova data
        <input
          type="date"
          value={day}
          min={localDay(new Date(), item.timezone)}
          max={addDays(localDay(new Date(), item.timezone), 60)}
          onChange={(event) => {
            setDay(event.target.value);
            setSlot('');
            setKey(crypto.randomUUID());
          }}
          required
        />
      </label>
      <RemoteState loading={data.loading} error={data.error} retry={data.reload} />
      <div className="slot-grid">
        {data.data?.slots.map((value) => (
          <button
            className={`slot-button ${slot === value.starts_at ? 'selected' : ''}`}
            key={value.starts_at}
            type="button"
            onClick={() => {
              setSlot(value.starts_at);
              setKey(crypto.randomUUID());
            }}
          >
            {displayTime(value.starts_at, item.timezone)}
          </button>
        ))}
      </div>
      {data.data && !data.data.slots.length && <p>Nenhum horário livre nesta data.</p>}
      {data.data && (
        <small>
          Valor atual do serviço: {money(data.data.service.price_cents)} · {data.data.service.duration_minutes} min. A
          remarcação utiliza esse valor.
        </small>
      )}
      {error && (
        <div className="notice error" role="alert">
          {error}
        </div>
      )}
      <button
        className="primary-button"
        disabled={!slot || busy || !data.data?.slots.some((value) => value.starts_at === slot)}
      >
        {busy ? 'Remarcando…' : 'Confirmar remarcação'}
      </button>
    </form>
  );
}
export function AppointmentsList({
  scope,
  spaceId = null,
  canManage = false,
  professionalId = null,
}: {
  scope: 'admin' | 'space' | 'customer' | 'work';
  spaceId?: string | null;
  canManage?: boolean;
  /** Mostra só a agenda deste profissional ("Minha agenda"). */
  professionalId?: string | null;
}) {
  const auth = useAuth();
  const [from, setFrom] = useState(addDays(localDay(), -30));
  const [to, setTo] = useState(addDays(localDay(), 60));
  const [status, setStatus] = useState('');
  const [page, setPage] = useState(0);
  const [busy, setBusy] = useState('');
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const [confirmCancel, setConfirmCancel] = useState('');
  const [cancelReason, setCancelReason] = useState('');
  // Depois que o espaço cancela ou remarca: oferece avisar o cliente pelo WhatsApp.
  const [notify, setNotify] = useState<{
    item: Appointment;
    kind: 'cancelled' | 'rescheduled';
    reason?: string;
    startsAt?: string;
  } | null>(null);
  const [reschedule, setReschedule] = useState('');
  const [paying, setPaying] = useState('');
  const [calendarRevision, setCalendarRevision] = useState(0);
  // Lista ou calendário do mês; a escolha fica lembrada neste aparelho.
  const [view, setView] = useState<'list' | 'calendar'>(() => {
    try {
      return window.localStorage.getItem('zelupia:agenda-view') === 'calendar' ? 'calendar' : 'list';
    } catch {
      return 'list';
    }
  });
  function chooseView(next: 'list' | 'calendar') {
    setView(next);
    try {
      window.localStorage.setItem('zelupia:agenda-view', next);
    } catch {
      // armazenamento indisponível
    }
  }
  const appointments = useRemote(
    `agenda:${auth.session?.user.id}:${scope}:${spaceId}:${professionalId}:${from}:${to}:${status}:${page}`,
    async (signal) => {
      const result = await requireSupabase()
        .rpc('list_appointments', {
          p_scope: scope,
          p_space: spaceId!,
          p_from: from,
          p_to: to,
          p_status: status,
          p_limit: 20,
          p_offset: page * 20,
          ...(professionalId ? { p_professional: professionalId } : {}),
        })
        .abortSignal(signal);
      if (result.error) throw result.error;
      return result.data;
    },
  );
  const total = Number(appointments.data?.[0]?.total_count ?? 0);
  async function change(item: Appointment, next: 'cancelled' | 'completed') {
    if (busy) return;
    setBusy(item.id);
    setError('');
    setMessage('');
    try {
      const result = await requireSupabase().rpc('change_appointment', {
        p_id: item.id,
        p_status: next,
        p_reason: next === 'cancelled' ? cancelReason.trim().slice(0, 500) : '',
      });
      if (result.error) throw result.error;
      const bySpace = next === 'cancelled' && scope !== 'customer' && item.kind === 'appointment';
      setMessage(
        next === 'cancelled'
          ? bySpace
            ? 'Cancelamento realizado. O cliente vai ver um aviso no app.'
            : item.kind === 'appointment' && scope === 'customer'
              ? 'Cancelamento realizado. O espaço foi avisado.'
              : 'Cancelamento realizado.'
          : 'Atendimento concluído.',
      );
      setNotify(bySpace ? { item, kind: 'cancelled', reason: cancelReason.trim() } : null);
      setConfirmCancel('');
      setCancelReason('');
      appointments.reload();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy('');
    }
  }
  async function changeMethod(item: Appointment, method: string) {
    if (busy || !method || method === item.payment_method) return;
    setBusy(item.id);
    setError('');
    setMessage('');
    try {
      const result = await requireSupabase().rpc('set_payment_method', { p_id: item.id, p_method: method });
      if (result.error) throw result.error;
      setMessage(`Forma de pagamento alterada para ${paymentMethodLabel(method)}.`);
      appointments.reload();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy('');
    }
  }
  async function markPayment(item: Appointment, paid: boolean) {
    if (busy) return;
    setBusy(item.id);
    setError('');
    setMessage('');
    try {
      const result = await requireSupabase().rpc('mark_payment', { p_id: item.id, p_paid: paid });
      if (result.error) throw result.error;
      setMessage(paid ? `PIX de ${item.customer_name} confirmado.` : 'Pagamento voltou para pendente.');
      appointments.reload();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy('');
    }
  }
  return (
    <section className="appointments-section">
      <div className="table-toolbar">
        {view === 'list' && (
          <>
            <label>
              De
              <input
                aria-label="Agendamentos a partir de"
                type="date"
                value={from}
                max={to || undefined}
                onChange={(event) => {
                  setFrom(event.target.value);
                  setPage(0);
                }}
              />
            </label>
            <label>
              Até
              <input
                aria-label="Agendamentos até"
                type="date"
                value={to}
                min={from || undefined}
                onChange={(event) => {
                  setTo(event.target.value);
                  setPage(0);
                }}
              />
            </label>
          </>
        )}
        <label>
          Situação
          <select
            value={status}
            onChange={(event) => {
              setStatus(event.target.value);
              setPage(0);
            }}
          >
            <option value="">Todas as situações</option>
            <option value="confirmed">Confirmados</option>
            <option value="completed">Concluídos</option>
            <option value="cancelled">Cancelados</option>
            <option value="payment_pending">Pagamento pendente</option>
            <option value="rescheduled">Remarcados</option>
          </select>
        </label>
        <button
          className="secondary-button refresh-button"
          onClick={() => {
            appointments.reload();
            setCalendarRevision((value) => value + 1);
          }}
          disabled={appointments.loading}
        >
          <RefreshCw size={16} className={appointments.loading ? 'spin' : ''} /> Atualizar
        </button>
        <div className="view-toggle" role="group" aria-label="Forma de exibir a agenda">
          <button type="button" aria-pressed={view === 'list'} onClick={() => chooseView('list')}>
            <List size={16} /> Lista
          </button>
          <button type="button" aria-pressed={view === 'calendar'} onClick={() => chooseView('calendar')}>
            <CalendarRange size={16} /> Calendário
          </button>
        </div>
      </div>
      {view === 'calendar' ? (
        <AgendaCalendar
          revision={calendarRevision}
          scope={scope}
          spaceId={spaceId}
          professionalId={professionalId}
          status={status}
          showSpace={scope !== 'space'}
        />
      ) : (
        <>
          {error && (
            <div className="notice error" role="alert">
              {error}
            </div>
          )}
          {message && (
            <div className="notice success" role="status">
              {message}
            </div>
          )}
          {notify && (
            <div className="notice whatsapp-notify" role="status">
              {whatsappLink(notify.item.customer_phone, notifyMessage(notify)) ? (
                <>
                  <span>Quer avisar {notify.item.customer_name} agora pelo WhatsApp? A mensagem já vai pronta.</span>
                  <a
                    className="whatsapp-link"
                    href={whatsappLink(notify.item.customer_phone, notifyMessage(notify))!}
                    target="_blank"
                    rel="noreferrer"
                    onClick={() => setNotify(null)}
                  >
                    <MessageCircle size={15} /> Avisar cliente no WhatsApp
                  </a>
                </>
              ) : (
                <span>{notify.item.customer_name} não tem telefone cadastrado. O aviso aparece no app dele.</span>
              )}
              <button className="text-button" onClick={() => setNotify(null)}>
                Fechar
              </button>
            </div>
          )}
          <RemoteState loading={appointments.loading} error={appointments.error} retry={appointments.reload} />
          {appointments.data && !appointments.data.length && (
            <div className="dashboard-empty">
              <CalendarDays size={35} />
              <h3>Nenhum atendimento neste período.</h3>
              <p>
                {scope === 'customer'
                  ? 'Seu próximo momento de cuidado está esperando por você.'
                  : 'Os atendimentos aparecerão aqui conforme forem agendados.'}
              </p>
              {scope === 'customer' && (
                <Link className="primary-button" to="/buscar">
                  Encontrar um serviço
                </Link>
              )}
            </div>
          )}
          <div className="appointment-cards">
            {appointments.data?.map((item) => (
              <article className="appointment-card" key={item.id}>
                <div className="appointment-date">
                  <CalendarDays size={20} />
                  <strong>{displayDate(item.starts_at, item.timezone)}</strong>
                  <small>{item.timezone}</small>
                </div>
                <div className="appointment-detail">
                  <div className="inline-heading">
                    <h3>{item.kind === 'block' ? 'Bloqueio de agenda' : item.service_name}</h3>
                    <span className="badge-row">
                      <span className={`status-badge ${item.status}`}>{statusLabels[item.status]}</span>
                      {item.status !== 'cancelled' && item.rescheduled_at && (
                        <span className="status-badge rescheduled" title={rescheduledTitle(item, scope === 'customer')}>
                          Remarcado
                        </span>
                      )}
                      {item.status !== 'cancelled' && item.payment_status === 'pending' && (
                        <span className="status-badge pending">
                          {item.payment_claimed_at ? 'Cliente informou o PIX' : 'Aguardando pagamento'}
                        </span>
                      )}
                      {item.payment_status === 'paid' && <span className="status-badge approved">PIX pago</span>}
                    </span>
                  </div>
                  <p>
                    {item.space_name} · {item.professional_name}
                  </p>
                  {scope !== 'customer' && item.kind === 'appointment' && (
                    <p className="appointment-customer">
                      Cliente: <strong>{item.customer_name}</strong>
                      {item.customer_phone && (
                        <>
                          {' · '}
                          <a href={`tel:${item.customer_phone.replace(/[^\d+]/g, '')}`}>
                            {formatPhone(item.customer_phone)}
                          </a>
                        </>
                      )}
                      {whatsappLink(item.customer_phone) && (
                        <a
                          className="whatsapp-link"
                          href={
                            whatsappLink(
                              item.customer_phone,
                              `Olá, ${item.customer_name}! Aqui é do ${item.space_name}, sobre seu horário de ${item.service_name} em ${displayDate(item.starts_at, item.timezone)}.`,
                            )!
                          }
                          target="_blank"
                          rel="noreferrer"
                          aria-label={`Chamar ${item.customer_name} no WhatsApp`}
                        >
                          <MessageCircle size={15} /> WhatsApp
                        </a>
                      )}
                    </p>
                  )}
                  <small>
                    Até {displayTime(item.ends_at, item.timezone)}{' '}
                    {item.kind === 'appointment' && `· ${money(item.price_cents)}`}
                  </small>
                  {item.status !== 'cancelled' && item.rescheduled_at && (
                    <small className="rescheduled-info">{rescheduledTitle(item, scope === 'customer')}</small>
                  )}
                  {item.kind === 'appointment' &&
                    (scope === 'customer' &&
                    item.status === 'confirmed' &&
                    new Date(item.starts_at) > new Date() &&
                    acceptedMethods(item.space_payment_methods).length ? (
                      <label className="payment-method-change">
                        Vou pagar com
                        <select
                          value={item.payment_method ?? ''}
                          disabled={busy === item.id}
                          onChange={(event) => void changeMethod(item, event.target.value)}
                        >
                          {!item.payment_method && <option value="">Escolha a forma</option>}
                          {acceptedMethods(item.space_payment_methods).map((method) => (
                            <option key={method} value={method}>
                              {paymentMethodLabel(method)}
                            </option>
                          ))}
                        </select>
                      </label>
                    ) : (
                      item.payment_method && (
                        <small className="payment-method-info">
                          {scope === 'customer' ? 'Pagamento' : 'Cliente vai pagar com'}:{' '}
                          <strong>{paymentMethodLabel(item.payment_method)}</strong>
                        </small>
                      )
                    ))}
                  {item.payment_status && item.payment_due_cents !== null && (
                    <small>
                      PIX: {money(item.payment_due_cents)}
                      {item.payment_due_cents < item.price_cents
                        ? ` de sinal · restante ${money(item.price_cents - item.payment_due_cents)} no atendimento`
                        : ' (valor total)'}
                    </small>
                  )}
                  <div className="row-actions">
                    {scope === 'customer' && item.status === 'confirmed' && item.payment_status === 'pending' && (
                      <button className="text-button" onClick={() => setPaying(paying === item.id ? '' : item.id)}>
                        <QrCode size={14} /> {paying === item.id ? 'Fechar PIX' : 'Pagar com PIX'}
                      </button>
                    )}
                    {scope !== 'customer' &&
                      canManage &&
                      item.status !== 'cancelled' &&
                      item.payment_status === 'pending' && (
                        <button
                          className="secondary-button small"
                          disabled={Boolean(busy)}
                          onClick={() => void markPayment(item, true)}
                        >
                          <Check size={14} /> Marcar como pago
                        </button>
                      )}
                    {scope !== 'customer' && canManage && item.payment_status === 'paid' && (
                      <button
                        className="text-button"
                        disabled={Boolean(busy)}
                        onClick={() => void markPayment(item, false)}
                      >
                        Desfazer pagamento
                      </button>
                    )}
                    {item.status === 'confirmed' && (canManage || scope === 'customer') && (
                      <>
                        {item.kind === 'appointment' && new Date(item.starts_at) > new Date() && (
                          <button
                            className="text-button"
                            onClick={() => setReschedule(reschedule === item.id ? '' : item.id)}
                          >
                            <CalendarClock size={14} /> Remarcar
                          </button>
                        )}
                        <button
                          className="text-button danger-text"
                          disabled={Boolean(busy)}
                          onClick={() => setConfirmCancel(confirmCancel === item.id ? '' : item.id)}
                        >
                          <X size={14} />
                          {item.kind === 'block' ? 'Remover bloqueio' : 'Cancelar'}
                        </button>
                        {canManage && item.kind === 'appointment' && new Date(item.ends_at) <= new Date() && (
                          <button
                            className="text-button"
                            disabled={Boolean(busy)}
                            onClick={() => void change(item, 'completed')}
                          >
                            <Check size={14} /> Concluir atendimento
                          </button>
                        )}
                      </>
                    )}
                  </div>
                  {paying === item.id && item.payment_due_cents !== null && (
                    <CustomerPayment
                      appointment={{
                        id: item.id,
                        service_name: item.service_name,
                        space_name: item.space_name,
                        starts_at: item.starts_at,
                        timezone: item.timezone,
                        price_cents: item.price_cents,
                        payment_due_cents: item.payment_due_cents,
                        payment_claimed_at: item.payment_claimed_at,
                      }}
                      spaceId={item.establishment_id}
                    />
                  )}
                  {confirmCancel === item.id && (
                    <div className="inline-confirm">
                      {item.kind === 'appointment' && (
                        <div className="cancel-reason">
                          <label>
                            Motivo (opcional)
                            <input
                              value={cancelReason}
                              maxLength={200}
                              placeholder={
                                scope === 'customer' ? 'Ex.: Tive um imprevisto' : 'Ex.: Profissional indisponível'
                              }
                              onChange={(event) => setCancelReason(event.target.value)}
                            />
                          </label>
                          {scope !== 'customer' && (
                            <div className="reason-chips">
                              {CANCEL_REASONS.map((reason) => (
                                <button
                                  key={reason}
                                  type="button"
                                  className={`chip${cancelReason === reason ? ' selected' : ''}`}
                                  onClick={() => setCancelReason(reason)}
                                >
                                  {reason}
                                </button>
                              ))}
                            </div>
                          )}
                        </div>
                      )}
                      <span>Confirmar {item.kind === 'block' ? 'remoção do bloqueio' : 'cancelamento'}?</span>
                      <button
                        className="danger-button"
                        disabled={Boolean(busy)}
                        onClick={() => void change(item, 'cancelled')}
                      >
                        {busy === item.id ? 'Aguarde…' : 'Sim, confirmar'}
                      </button>
                      <button
                        className="text-button"
                        onClick={() => {
                          setConfirmCancel('');
                          setCancelReason('');
                        }}
                      >
                        Voltar
                      </button>
                    </div>
                  )}
                  {reschedule === item.id && (
                    <Reschedule
                      item={item}
                      close={() => setReschedule('')}
                      done={(startsAt) => {
                        setReschedule('');
                        setMessage(
                          scope === 'customer'
                            ? 'Agendamento remarcado. O espaço foi avisado.'
                            : 'Agendamento remarcado. O cliente vai ver um aviso no app.',
                        );
                        setNotify(scope === 'customer' ? null : { item, kind: 'rescheduled', startsAt });
                        appointments.reload();
                      }}
                    />
                  )}
                </div>
              </article>
            ))}
          </div>
          {total > 20 && (
            <div className="pagination">
              <button className="chip" disabled={page === 0} onClick={() => setPage(page - 1)}>
                <ChevronLeft size={15} /> Anterior
              </button>
              <span>
                {page + 1} / {Math.ceil(total / 20)}
              </span>
              <button className="chip" disabled={(page + 1) * 20 >= total} onClick={() => setPage(page + 1)}>
                Próxima <ChevronRight size={15} />
              </button>
            </div>
          )}
        </>
      )}
    </section>
  );
}
export function AppointmentsPage() {
  return (
    <section className="account-page">
      <div className="account-heading">
        <span className="account-avatar">
          <CalendarDays size={27} />
        </span>
        <div>
          <span className="eyebrow">UM TEMPO PARA VOCÊ</span>
          <h1>
            Meus agendamentos<span>.</span>
          </h1>
          <p>Acompanhe seus próximos cuidados e seu histórico.</p>
        </div>
      </div>
      <AppointmentsList scope="customer" />
    </section>
  );
}

/** PIX de um agendamento pendente, na lista do cliente. */
function CustomerPayment({ appointment, spaceId }: { appointment: PayableAppointment; spaceId: string }) {
  const info = useBookingPayment(spaceId);
  if (!info.data)
    return info.loading || info.error ? (
      <RemoteState loading={info.loading} error={info.error} retry={info.reload} />
    ) : (
      <div className="notice">O espaço desativou o PIX. Combine o pagamento diretamente com ele.</div>
    );
  return <PaymentBox appointment={appointment} info={info.data} />;
}
