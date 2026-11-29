import { describe, expect, it } from 'vitest';
import { whatsappLink } from './whatsapp';

describe('whatsappLink', () => {
  it('monta o link com DDI 55', () => {
    expect(whatsappLink('(88) 99999-8888')).toBe('https://wa.me/5588999998888');
    expect(whatsappLink('+55 88 3333-4444')).toBe('https://wa.me/558833334444');
  });
  it('inclui a mensagem', () => {
    expect(whatsappLink('88999998888', 'Olá, Ana!')).toBe('https://wa.me/5588999998888?text=Ol%C3%A1%2C%20Ana!');
  });
  it('ignora telefones inválidos', () => {
    expect(whatsappLink('123')).toBeNull();
    expect(whatsappLink(null)).toBeNull();
  });
});
