import { describe, expect, it } from 'vitest';
import { money } from './catalog';
describe('Valores monetários do catálogo', () => {
  it('preserva centavos em reais', () => {
    expect(money(2590)).toMatch(/R\$\s*25,90/);
  });
  it('formata zero sem valores negativos ou perda de precisão', () => {
    expect(money(0)).toMatch(/R\$\s*0,00/);
  });
});
