import type { PixKeyType } from './pix';

export type BookingPaymentInfo = {
  enabled: boolean;
  pix_key_type: PixKeyType;
  pix_key: string;
  pix_holder: string;
  pix_city: string;
  deposit_percent: number;
  whatsapp: string;
  instructions: string;
};

export type SpacePaymentSettings = Omit<BookingPaymentInfo, 'enabled'> & { enabled: boolean };

/** Valor cobrado no PIX ao agendar. 0% ou 100% = valor total (sem divisão). */
export function dueCents(priceCents: number, percent: number) {
  if (percent <= 0 || percent >= 100) return priceCents;
  return Math.round((priceCents * percent) / 100);
}

export function isSplit(percent: number) {
  return percent > 0 && percent < 100;
}
