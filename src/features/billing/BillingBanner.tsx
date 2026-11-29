import { Link } from 'react-router-dom';
import { CreditCard, Gift, TriangleAlert } from 'lucide-react';
import { BILLING_LABELS, billingMessage, billingTone, type SpaceBilling } from '../../lib/billing';

/** Aviso no topo do painel do espaço sobre o teste grátis e a assinatura. */
export function BillingBanner({ billing, spaceId }: { billing: SpaceBilling; spaceId: string }) {
  if (billing.status === 'active') return null;
  const tone = billingTone(billing.status);
  const Icon = billing.status === 'trial' ? Gift : tone === 'suspended' ? TriangleAlert : CreditCard;
  return (
    <div className={`billing-banner ${tone}`} role={tone === 'suspended' ? 'alert' : 'status'}>
      <Icon size={22} aria-hidden="true" />
      <div>
        <strong>{BILLING_LABELS[billing.status]}</strong>
        <span>{billingMessage(billing)}</span>
      </div>
      <Link
        className={tone === 'approved' ? 'secondary-button' : 'primary-button'}
        to={`/painel/assinatura?espaco=${spaceId}`}
      >
        {billing.status === 'trial' ? 'Ver planos' : 'Pagar com PIX'}
      </Link>
    </div>
  );
}
