import { describe, expect, it } from 'vitest';
import { formatEmail, formatMoney, formatMoneyTyping, formatPhone, formatSlug } from './masks';

describe('formatPhone', () => {
  it('formata enquanto digita', () => {
    expect(formatPhone('8')).toBe('(8');
    expect(formatPhone('88')).toBe('(88');
    expect(formatPhone('889')).toBe('(88) 9');
    expect(formatPhone('8899999')).toBe('(88) 9999-9');
    expect(formatPhone('8833334444')).toBe('(88) 3333-4444');
    expect(formatPhone('88999998888')).toBe('(88) 99999-8888');
  });
  it('ignora letras, excesso de dígitos e o +55', () => {
    expect(formatPhone('88a9999988889')).toBe('(88) 99999-8888');
    expect(formatPhone('+55 88 99999-8888')).toBe('(88) 99999-8888');
    expect(formatPhone('')).toBe('');
  });
});

describe('dinheiro', () => {
  it('aceita só números e uma vírgula', () => {
    expect(formatMoneyTyping('35.9')).toBe('35,9');
    expect(formatMoneyTyping('R$ 1a2,345')).toBe('12,34');
    expect(formatMoneyTyping(',5')).toBe('0,5');
  });
  it('completa as casas decimais ao sair', () => {
    expect(formatMoney('35')).toBe('35,00');
    expect(formatMoney('035,9')).toBe('35,90');
    expect(formatMoney('')).toBe('');
  });
});

describe('texto', () => {
  it('e-mail sem espaços e em minúsculas', () => {
    expect(formatEmail(' Voce@Exemplo.COM ')).toBe('voce@exemplo.com');
  });
  it('identificador sem acento e com hífen', () => {
    expect(formatSlug('Depilação a Laser')).toBe('depilacao-a-laser');
    expect(formatSlug('Unhas  & Mãos')).toBe('unhas-maos');
  });
});
