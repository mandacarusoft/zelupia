import { describe, expect, it } from 'vitest';
import { crc16, normalizePixKey, pixKeyError, pixPayload } from './pix';

describe('pix', () => {
  it('calcula o CRC16-CCITT', () => {
    expect(crc16('123456789')).toBe('29B1');
  });
  it('gera o copia e cola com valor, nome e cidade', () => {
    const code = pixPayload({ key: 'pix@zelupia.com', name: 'Zelupia Ltda', city: 'Ipaumirim', amountCents: 4990 });
    expect(code.startsWith('000201')).toBe(true);
    expect(code).toContain('0014br.gov.bcb.pix0115pix@zelupia.com');
    expect(code).toContain('540549.90');
    expect(code).toContain('5802BR5912ZELUPIA LTDA6009IPAUMIRIM');
    expect(code.slice(-8, -4)).toBe('6304');
    expect(crc16(code.slice(0, -4))).toBe(code.slice(-4));
  });
  it('remove acentos e limita tamanhos', () => {
    const code = pixPayload({
      key: '12345678901',
      name: 'Salão da Conceição e Família',
      city: 'São João do Jaguaribe',
    });
    expect(code).toContain('5925SALAO DA CONCEICAO E FAMI');
    expect(code).toContain('6015SAO JOAO DO JAG');
    expect(code).not.toMatch(/5303986540/);
  });
  it('normaliza e valida chaves', () => {
    expect(normalizePixKey('phone', '(88) 99999-8888')).toBe('+5588999998888');
    expect(normalizePixKey('cpf', '123.456.789-01')).toBe('12345678901');
    expect(pixKeyError('cpf', '123')).not.toBe('');
    expect(pixKeyError('email', 'Pix@Zelupia.com')).toBe('');
    expect(pixKeyError('random', '123e4567-e89b-12d3-a456-426614174000')).toBe('');
  });
});
