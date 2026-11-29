import { CalendarClock, Headset, ReceiptText } from 'lucide-react';
import { RemoteState } from '../../components/RemoteState';
import {
  BILLING_LABELS,
  billingMessage,
  billingTone,
  brl,
  needsPayment,
  shortDate,
  type SpaceBilling,
} from '../../lib/billing';
import { PixPayment } from './PixPayment';
import { pixTxid } from './useSpaceBilling';

type Remote = { data: SpaceBilling | null; loading: boolean; error: unknown; reload: () => void };

export function SubscriptionPage({ billing, space }: { billing: Remote; space: { id: string; name: string } }) {
  if (!billing.data) return <RemoteState loading={billing.loading} error={billing.error} retry={billing.reload} />;
  const b = billing.data;
  const tone = billingTone(b.status);
  const period = b.period_days === 30 ? 'mês' : `${b.period_days} dias`;
  return (
    <div className="subscription-page">
      <section className="surface subscription-summary">
        <div className="panel-heading">
          <div>
            <h2>
              <ReceiptText size={19} /> {b.plan_name}
            </h2>
            <p>
              {brl(b.price_cents)} por {period} · tudo liberado: agenda, serviços, profissionais e página no catálogo.
            </p>
          </div>
          <span className={`status-badge ${tone}`}>{BILLING_LABELS[b.status]}</span>
        </div>
        <p className={`notice ${tone === 'suspended' ? 'error' : tone === 'pending' ? 'warning' : 'success'}`}>
          {billingMessage(b)}
        </p>
        <dl className="subscription-dates">
          {b.trial_ends_at && (
            <div>
              <dt>
                <CalendarClock size={15} /> Teste grátis até
              </dt>
              <dd>{shortDate(b.trial_ends_at)}</dd>
            </div>
          )}
          {b.paid_until && (
            <div>
              <dt>
                <CalendarClock size={15} /> Pago até
              </dt>
              <dd>{shortDate(b.paid_until)}</dd>
            </div>
          )}
          {b.status !== 'suspended' && b.status !== 'trial' && b.grace_days > 0 && (
            <div>
              <dt>Tolerância após o vencimento</dt>
              <dd>
                {b.grace_days} {b.grace_days === 1 ? 'dia' : 'dias'}
              </dd>
            </div>
          )}
        </dl>
        {b.blocked && (
          <p className="field-caption">
            Enquanto o pagamento não for confirmado, seu espaço não aparece no catálogo e não recebe novos agendamentos.
            Os agendamentos já marcados continuam valendo, e nada do que você cadastrou é apagado.
          </p>
        )}
      </section>

      <section className="surface">
        <div className="panel-heading">
          <div>
            <h2>{needsPayment(b.status) ? 'Pague com PIX' : 'Pagamento por PIX'}</h2>
            <p>
              {needsPayment(b.status)
                ? 'Use o QR Code ou o PIX copia e cola. O valor já vem preenchido.'
                : 'Quando quiser assinar ou renovar, é só pagar por aqui.'}
            </p>
          </div>
        </div>
        <PixPayment
          keyType={b.pix_key_type}
          pixKey={b.pix_key}
          holder={b.pix_holder}
          city={b.pix_city}
          amountCents={b.price_cents}
          description={`Zelupia ${space.name}`}
          txid={pixTxid(space.id)}
        />
        {b.payment_instructions && <p className="payment-instructions">{b.payment_instructions}</p>}
        {b.support_contact && (
          <p className="field-caption">
            <Headset size={15} /> Dúvidas ou envio de comprovante: <strong>{b.support_contact}</strong>
          </p>
        )}
        <p className="field-caption">
          Depois que a Zelupia confirmar o pagamento, o acesso é liberado e a nova data aparece aqui.
        </p>
      </section>
    </div>
  );
}
