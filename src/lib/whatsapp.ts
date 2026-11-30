/** Link do WhatsApp (wa.me) para um telefone brasileiro, com mensagem opcional. */
export function whatsappLink(phone: string | null | undefined, message = ''): string | null {
  if (!phone) return null;
  let digits = phone.replace(/\D/g, '');
  if (digits.length === 10 || digits.length === 11) digits = `55${digits}`;
  if (!/^55\d{10,11}$/.test(digits)) return null;
  return `https://wa.me/${digits}${message ? `?text=${encodeURIComponent(message)}` : ''}`;
}
