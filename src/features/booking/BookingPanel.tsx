import { useRef, useState } from 'react';
import { Link, useLocation } from 'react-router-dom';
import { CalendarDays, CheckCircle2 } from 'lucide-react';
import { useAuth } from '../auth/auth-context';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { RemoteState } from '../../components/RemoteState';
import { friendlyError } from '../../lib/errors';
import { addDays, displayDate, displayTime, localDay } from '../../lib/dates';
import { money } from '../catalog/catalog';
import type { Database } from '../../types/database';

type Service = Pick<
  Database['public']['Tables']['services']['Row'],
  'id' | 'name' | 'price_cents' | 'duration_minutes' | 'buffer_minutes'
>;
type Professional = { id: string; display_name: string };
export function BookingPanel({
  services,
  professionals,
  timezone,
  notice,
}: {
  services: Service[];
  professionals: Professional[];
  timezone: string;
  notice: number;
}) {
  const auth = useAuth();
  const location = useLocation();
  const [serviceId, setServiceId] = useState(services[0]?.id ?? '');
  const [professionalId, setProfessionalId] = useState('');
  const [day, setDay] = useState(localDay(new Date(), timezone));
  const [slot, setSlot] = useState('');
  const [busy, setBusy] = useState(false);
  const lock = useRef(false);
  const requestKey = useRef(crypto.randomUUID());
  const [error, setError] = useState('');
  const [confirmed, setConfirmed] = useState('');
  const service = services.find((item) => item.id === serviceId);
  const assignments = useRemote(`assignments:${serviceId}`, async (signal) => {
    if (!serviceId) return [];
    const result = await requireSupabase()
      .from('professional_services')
      .select('professional_id')
      .eq('service_id', serviceId)
      .limit(100)
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
  const eligible = professionals.filter((person) =>
    assignments.data?.some((assignment) => assignment.professional_id === person.id),
  );
  const selectedProfessional = eligible.find((person) => person.id === professionalId)?.id ?? eligible[0]?.id ?? '';
  const slots = useRemote(`slots:${serviceId}:${selectedProfessional}:${day}`, async (signal) => {
    if (!serviceId || !selectedProfessional || !day) return [];
    const result = await requireSupabase()
      .rpc('available_slots', { p_professional: selectedProfessional, p_service: serviceId, p_day: day })
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
  function resetChoice() {
    setSlot('');
    setError('');
    requestKey.current = crypto.randomUUID();
  }
  async function book() {
    if (!slot || !service || lock.current) return;
    lock.current = true;
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().rpc('book_appointment', {
        p_professional: selectedProfessional,
        p_service: serviceId,
        p_starts_at: slot,
        p_key: requestKey.current,
        p_expected_price: service.price_cents,
        p_expected_duration: service.duration_minutes + service.buffer_minutes,
      });
      if (result.error) throw result.error;
      setConfirmed(slot);
      slots.reload();
    } catch (cause) {
      setError(friendlyError(cause));
      slots.reload();
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  if (confirmed)
    return (
      <section className="booking-panel booking-success" role="status">
        <CheckCircle2 size={35} />
        <h2>Seu cuidado está agendado!</h2>
        <p>
          {service?.name} · {displayDate(confirmed, timezone)}
        </p>
        <Link className="primary-button" to="/agendamentos">
          Ver meus agendamentos
        </Link>
      </section>
    );
  return (
    <section className="booking-panel" aria-labelledby="booking-title">
      <span className="eyebrow">RESERVE SEU MOMENTO</span>
      <h2 id="booking-title">
        <CalendarDays size={21} /> Vamos agendar?
      </h2>
      <div className="app-form">
        <label>
          Escolha o serviço
          <select
            value={serviceId}
            onChange={(event) => {
              setServiceId(event.target.value);
              setProfessionalId('');
              resetChoice();
            }}
          >
            {services.map((item) => (
              <option value={item.id} key={item.id}>
                {item.name} · {money(item.price_cents)}
              </option>
            ))}
          </select>
        </label>
        <label>
          Profissional
          <select
            value={selectedProfessional}
            onChange={(event) => {
              setProfessionalId(event.target.value);
              resetChoice();
            }}
            disabled={!eligible.length}
          >
            <option value="" disabled>
              {assignments.loading ? 'Carregando…' : 'Nenhum profissional disponível'}
            </option>
            {eligible.map((person) => (
              <option key={person.id} value={person.id}>
                {person.display_name}
              </option>
            ))}
          </select>
        </label>
        <label>
          Data
          <input
            type="date"
            value={day}
            min={localDay(new Date(), timezone)}
            max={addDays(localDay(new Date(), timezone), 60)}
            onChange={(event) => {
              setDay(event.target.value);
              resetChoice();
            }}
            required
          />
        </label>
      </div>
      <RemoteState
        loading={assignments.loading || slots.loading}
        error={assignments.error || slots.error}
        retry={() => {
          assignments.reload();
          slots.reload();
        }}
      />
      {!slots.loading && !slots.error && (
        <>
          <p className="field-caption">Horários no fuso {timezone}</p>
          <div className="slot-grid">
            {slots.data?.map((item) => (
              <button
                className={`slot-button ${slot === item.starts_at ? 'selected' : ''}`}
                key={item.starts_at}
                aria-pressed={slot === item.starts_at}
                onClick={() => {
                  resetChoice();
                  setSlot(item.starts_at);
                }}
              >
                {displayTime(item.starts_at, timezone)}
              </button>
            ))}
          </div>
          {!slots.data?.length && (
            <p className="muted">Nenhum horário livre nesta data. Experimente outro dia ou profissional.</p>
          )}
        </>
      )}
      {slot && service && (
        <div className="booking-summary">
          <strong>
            {service.name} · {money(service.price_cents)}
          </strong>
          <span>
            {displayDate(slot, timezone)} · {service.duration_minutes} min
            {service.buffer_minutes ? ` + ${service.buffer_minutes} min de intervalo` : ''}
          </span>
          <small>
            Pagamento combinado diretamente com o espaço. Cancelamento e remarcação online até {notice} minutos antes.
          </small>
        </div>
      )}
      {error && (
        <div className="notice error" role="alert">
          {error}
        </div>
      )}
      {!auth.session ? (
        <Link className="primary-button" to={`/entrar?voltar=${encodeURIComponent(location.pathname)}`}>
          Entrar para agendar
        </Link>
      ) : (
        <button
          className="primary-button"
          disabled={!slot || busy || slots.loading || !slots.data?.some((item) => item.starts_at === slot)}
          onClick={book}
        >
          {busy ? 'Confirmando…' : 'Confirmar agendamento'}
        </button>
      )}
    </section>
  );
}
