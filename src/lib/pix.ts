/**
 * PIX "copia e cola" (BR Code estático, padrão EMV do Banco Central).
 * Gera o texto que o app do banco entende e que também vira o QR Code.
 */
export type PixKeyType = '' | 'cpf' | 'cnpj' | 'email' | 'phone' | 'random';

export const PIX_KEY_LABELS: Record<Exclude<PixKeyType, ''>, string> = {
  cpf: 'CPF',
  cnpj: 'CNPJ',
  email: 'E-mail',
  phone: 'Celular',
  random: 'Chave aleatória',
};

function field(id: string, value: string) {
  return `${id}${String(value.length).padStart(2, '0')}${value}`;
}

/** Texto em maiúsculas, sem acentos e só com caracteres aceitos pelo BR Code. */
function plain(value: string, max: number) {
  return value
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/[^A-Za-z0-9 ]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .toUpperCase()
    .slice(0, max);
}

/** CRC16-CCITT (polinômio 0x1021, valor inicial 0xFFFF). */
export function crc16(payload: string) {
  let crc = 0xffff;
  for (const byte of new TextEncoder().encode(payload)) {
    crc ^= byte << 8;
    for (let bit = 0; bit < 8; bit++) crc = crc & 0x8000 ? ((crc << 1) ^ 0x1021) & 0xffff : (crc << 1) & 0xffff;
  }
  return crc.toString(16).toUpperCase().padStart(4, '0');
}

/** Normaliza a chave para o formato do PIX (só dígitos, +55…, minúsculas). */
export function normalizePixKey(type: PixKeyType, key: string) {
  const value = key.trim();
  if (type === 'cpf' || type === 'cnpj') return value.replace(/\D/g, '');
  if (type === 'phone') {
    const digits = value.replace(/\D/g, '');
    return `+${digits.startsWith('55') && digits.length > 11 ? digits : `55${digits}`}`;
  }
  return value.toLowerCase();
}

/** Valida a chave conforme o tipo. Devolve a mensagem de erro ou ''. */
export function pixKeyError(type: PixKeyType, key: string) {
  if (!key.trim()) return '';
  const value = normalizePixKey(type, key);
  if (!type) return 'Escolha o tipo da chave PIX.';
  if (type === 'cpf' && !/^\d{11}$/.test(value)) return 'CPF precisa ter 11 dígitos.';
  if (type === 'cnpj' && !/^\d{14}$/.test(value)) return 'CNPJ precisa ter 14 dígitos.';
  if (type === 'phone' && !/^\+55\d{10,11}$/.test(value)) return 'Celular precisa ter DDD, ex.: (88) 99999-8888.';
  if (type === 'email' && !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(value)) return 'Informe um e-mail válido.';
  if (type === 'random' && !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(value))
    return 'Chave aleatória no formato 123e4567-e89b-12d3-a456-426614174000.';
  return '';
}

export function pixPayload({
  key,
  name,
  city,
  amountCents,
  txid = '***',
  description = '',
}: {
  key: string;
  name: string;
  city: string;
  amountCents?: number;
  txid?: string;
  description?: string;
}) {
  const account =
    field('00', 'br.gov.bcb.pix') + field('01', key) + (description ? field('02', plain(description, 40)) : '');
  const body =
    field('00', '01') +
    field('26', account) +
    field('52', '0000') +
    field('53', '986') +
    (amountCents && amountCents > 0 ? field('54', (amountCents / 100).toFixed(2)) : '') +
    field('58', 'BR') +
    field('59', plain(name, 25) || 'ZELUPIA') +
    field('60', plain(city, 15) || 'BRASIL') +
    field('62', field('05', txid.replace(/[^A-Za-z0-9*]/g, '').slice(0, 25) || '***')) +
    '6304';
  return body + crc16(body);
}
