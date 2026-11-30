/** Formas de pagamento no local que o espaço aceita e o cliente escolhe ao agendar. */
export const PAYMENT_METHODS = ['cash', 'pix', 'credit', 'debit'] as const;
export type PaymentMethod = (typeof PAYMENT_METHODS)[number];

export const PAYMENT_METHOD_LABELS: Record<PaymentMethod, string> = {
  cash: 'Dinheiro',
  pix: 'PIX',
  credit: 'Cartão de crédito',
  debit: 'Cartão de débito',
};

export function paymentMethodLabel(method: string | null | undefined) {
  return method && method in PAYMENT_METHOD_LABELS ? PAYMENT_METHOD_LABELS[method as PaymentMethod] : '';
}

/** Mantém só formas conhecidas, na ordem padrão. */
export function acceptedMethods(methods: readonly string[] | null | undefined): PaymentMethod[] {
  return PAYMENT_METHODS.filter((method) => methods?.includes(method));
}
