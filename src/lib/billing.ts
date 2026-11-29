import type { PixKeyType } from './pix';

/** Situação calculada no banco (private.billing_state). */
export type BillingStatus =
  | 'trial'
  | 'trial_ending'
  | 'trial_expired'
  | 'active'
  | 'due_soon'
  | 'overdue'
  | 'expired'
  | 'suspended';

export type SpaceBilling = {
  status: BillingStatus;
  plan_status: 'trial' | 'active' | 'suspended';
  ends_at: string | null;
  days_left: number | null;
  blocked: boolean;
  trial_ends_at: string | null;
  paid_until: string | null;
  grace_days: number;
  trial_days: number;
  plan_name: string;
  price_cents: number;
  period_days: number;
  pix_key_type: PixKeyType;
  pix_key: string;
  pix_holder: string;
  pix_city: string;
  payment_instructions: string;
  support_contact: string;
};

export type PlatformSettings = {
  trial_days: number;
  grace_days: number;
  plan_name: string;
  price_cents: number;
  period_days: number;
  pix_key_type: PixKeyType;
  pix_key: string;
  pix_holder: string;
  pix_city: string;
  payment_instructions: string;
  support_contact: string;
  updated_at: string;
};

export type TrialOffer = { trial_days: number; plan_name: string; price_cents: number; period_days: number };

export const BILLING_LABELS: Record<BillingStatus, string> = {
  trial: 'Teste grátis',
  trial_ending: 'Teste terminando',
  trial_expired: 'Teste encerrado',
  active: 'Assinatura ativa',
  due_soon: 'Vence em breve',
  overdue: 'Pagamento pendente',
  expired: 'Assinatura vencida',
  suspended: 'Suspenso',
};

/** Classe visual do selo (reaproveita as cores de status-badge). */
export function billingTone(status: BillingStatus) {
  if (status === 'trial' || status === 'active') return 'approved';
  if (status === 'trial_ending' || status === 'due_soon' || status === 'overdue') return 'pending';
  return 'suspended';
}

/** Precisa mostrar o PIX e chamar atenção? */
export function needsPayment(status: BillingStatus) {
  return status !== 'trial' && status !== 'active';
}

export function brl(cents: number) {
  return new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' }).format(cents / 100);
}

export function shortDate(value: string | null) {
  if (!value) return '';
  return new Intl.DateTimeFormat('pt-BR', {
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
    timeZone: 'America/Fortaleza',
  }).format(new Date(value));
}

export function daysText(days: number | null) {
  if (days === null) return '';
  if (days <= 0) return 'hoje';
  return days === 1 ? '1 dia' : `${days} dias`;
}

/** Frase curta do aviso no painel. */
export function billingMessage(b: Pick<SpaceBilling, 'status' | 'days_left' | 'ends_at' | 'grace_days'>) {
  const until = shortDate(b.ends_at);
  switch (b.status) {
    case 'trial':
      return `Você está no teste grátis. Restam ${daysText(b.days_left)} (até ${until}).`;
    case 'trial_ending':
      return b.days_left !== null && b.days_left <= 0
        ? 'Seu teste grátis termina hoje. Assine para continuar recebendo agendamentos.'
        : `Seu teste grátis termina em ${daysText(b.days_left)} (${until}). Assine para não perder o acesso.`;
    case 'trial_expired':
      return 'Seu teste grátis terminou. Seu espaço saiu do catálogo e o painel está só para consulta até o pagamento.';
    case 'active':
      return until ? `Assinatura em dia até ${until}.` : 'Assinatura ativa, sem vencimento.';
    case 'due_soon':
      return `Sua assinatura vence em ${daysText(b.days_left)} (${until}). Faça o PIX para renovar.`;
    case 'overdue':
      return `Sua assinatura venceu em ${until}. Pague em até ${b.grace_days} ${b.grace_days === 1 ? 'dia' : 'dias'} após o vencimento para não ter o espaço bloqueado.`;
    case 'expired':
      return 'Sua assinatura venceu. Seu espaço saiu do catálogo e o painel está só para consulta até o pagamento.';
    case 'suspended':
      return 'Seu espaço está suspenso. Ele saiu do catálogo e o painel está só para consulta. Fale com a Zelupia para regularizar.';
  }
}
