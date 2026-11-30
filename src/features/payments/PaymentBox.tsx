import { useState } from 'react';
import { CheckCircle2, Clock, MessageCircle } from 'lucide-react';
import { PixPayment } from '../billing/PixPayment';
import { requireSupabase } from '../../lib/supabase';
import { friendlyError } from '../../lib/errors';
import { displayDate } from '../../lib/dates';
import { brl } from '../../lib/billing';
import { isSplit, type BookingPaymentInfo } from '../../lib/payments';
import { whatsappLink } from '../../lib/whatsapp';

export type PayableAppointment = {
  id: string;
  service_name: string | null;
  space_name: string;
  starts_at: string;
  timezone: string;
  price_cents: number;
  payment_due_cents: number;
  payment_claimed_at: string | null;
};

/** QR Code do PIX do espaço com "Já paguei" e "Enviar comprovante" (WhatsApp do espaço). */
export function PaymentBox({ appointment, info }: { appointment: PayableAppointment; info: BookingPaymentInfo }) {
  const [claimed, setClaimed] = useState(Boolean(appointment.payment_claimed_at));
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const split = isSplit(info.deposit_percent);
  const rest = appointment.price_cents - appointment.payment_due_cents;
  const when = displayDate(appointment.starts_at, appointment.timezone);
  const receipt = whatsappLink(
    info.whatsapp,
    `Olá! Fiz o PIX de ${brl(appointment.payment_due_cents)} do meu agendamento de ${appointment.service_name ?? 'serviço'} em ${when}. Segue o comprovante.`,
  );
  async function claim() {
    if (busy) return;
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().rpc('claim_payment', { p_id: appointment.id });
      if (result.error) throw result.error;
      setClaimed(true);
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  return (
    <section className="payment-box" aria-label="Pagamento pelo PIX">
      <div className="payment-box-heading">
        <strong>
          {split
            ? `Pague o sinal de ${info.deposit_percent}% para garantir seu horário`
            : 'Pague pelo PIX para garantir seu horário'}
        </strong>
        <span>
          {split
            ? `${brl(appointment.payment_due_cents)} agora · ${brl(rest)} no dia do atendimento`
            : `Valor total: ${brl(appointment.payment_due_cents)}`}
        </span>
      </div>
      <PixPayment
        keyType={info.pix_key_type}
        pixKey={info.pix_key}
        holder={info.pix_holder}
        city={info.pix_city}
        amountCents={appointment.payment_due_cents}
        description={appointment.space_name}
        txid={`AG${appointment.id.replace(/-/g, '').slice(0, 20).toUpperCase()}`}
      />
      {info.instructions && <p className="payment-instructions">{info.instructions}</p>}
      <div className="payment-status">
        {claimed ? (
          <>
            <Clock size={16} /> Você avisou que pagou. Aguardando a confirmação do espaço.
          </>
        ) : (
          <>
            <Clock size={16} /> Aguardando pagamento.
          </>
        )}
      </div>
      <div className="payment-actions">
        {!claimed && (
          <button type="button" className="secondary-button small" disabled={busy} onClick={() => void claim()}>
            <CheckCircle2 size={15} /> Já paguei
          </button>
        )}
        {receipt && (
          <a className="whatsapp-link" href={receipt} target="_blank" rel="noreferrer">
            <MessageCircle size={15} /> Enviar comprovante
          </a>
        )}
      </div>
      {error && (
        <div className="notice error" role="alert">
          {error}
        </div>
      )}
    </section>
  );
}
