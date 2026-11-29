import { describe, expect, it } from 'vitest';
import { dueCents, isSplit } from './payments';

describe('sinal do PIX', () => {
  it('calcula o percentual antecipado', () => {
    expect(dueCents(3000, 50)).toBe(1500);
    expect(dueCents(3333, 30)).toBe(1000);
  });
  it('0% e 100% cobram o valor total', () => {
    expect(dueCents(3000, 0)).toBe(3000);
    expect(dueCents(3000, 100)).toBe(3000);
    expect(isSplit(0)).toBe(false);
    expect(isSplit(50)).toBe(true);
  });
});
