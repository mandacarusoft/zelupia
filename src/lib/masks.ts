/** Máscaras de digitação usadas pelos campos com data-mask (ver form-validation.ts). */

/** Telefone brasileiro: (88) 9999-9999 ou (88) 99999-9999. */
export function formatPhone(value: string): string {
  let digits = value.replace(/\D/g, '');
  if (digits.length > 11 && digits.startsWith('55')) digits = digits.slice(2);
  digits = digits.slice(0, 11);
  if (!digits) return '';
  if (digits.length <= 2) return `(${digits}`;
  const ddd = digits.slice(0, 2);
  const rest = digits.slice(2);
  if (rest.length <= 4) return `(${ddd}) ${rest}`;
  const split = rest.length === 9 ? 5 : 4;
  return `(${ddd}) ${rest.slice(0, split)}-${rest.slice(split)}`;
}

/** Valor em reais durante a digitação: só números e uma vírgula, até 2 casas. */
export function formatMoneyTyping(value: string): string {
  const clean = value.replace(/\./g, ',').replace(/[^\d,]/g, '');
  const [int = '', ...rest] = clean.split(',');
  const integer = int.slice(0, 6);
  if (!rest.length) return integer;
  return `${integer || '0'},${rest.join('').slice(0, 2)}`;
}

/** Valor em reais ao sair do campo: 35 → 35,00 · 35,9 → 35,90. */
export function formatMoney(value: string): string {
  const typed = formatMoneyTyping(value);
  if (!typed) return '';
  const [integer, decimals = ''] = typed.split(',');
  return `${Number(integer || '0')},${decimals.padEnd(2, '0')}`;
}

/** E-mail: sem espaços e em minúsculas. */
export function formatEmail(value: string): string {
  return value.replace(/\s/g, '').toLowerCase();
}

/** Identificador (slug): minúsculas, sem acento, espaços viram hífen. */
export function formatSlug(value: string): string {
  return value
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[\s_]+/g, '-')
    .replace(/[^a-z0-9-]/g, '')
    .replace(/-{2,}/g, '-');
}

/** CEP: 63340-000 */
export function formatCepMask(value: string): string {
  const digits = value.replace(/\D/g, '').slice(0, 8);
  return digits.length > 5 ? `${digits.slice(0, 5)}-${digits.slice(5)}` : digits;
}

export const masks = {
  phone: { typing: formatPhone, blur: formatPhone },
  money: { typing: formatMoneyTyping, blur: formatMoney },
  email: { typing: formatEmail, blur: formatEmail },
  cep: { typing: formatCepMask, blur: formatCepMask },
  slug: { typing: formatSlug, blur: (value: string) => formatSlug(value).replace(/^-+|-+$/g, '') },
} as const;

export type MaskName = keyof typeof masks;
