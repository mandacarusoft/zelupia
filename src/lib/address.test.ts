import { describe, expect, it } from 'vitest';
import { findCity, formatCep, normalizeName } from './address';

describe('endereço', () => {
  it('formata o CEP', () => {
    expect(formatCep('63340000')).toBe('63340-000');
    expect(formatCep('633')).toBe('633');
    expect(formatCep('63.340-000123')).toBe('63340-000');
  });
  it('encontra a cidade do IBGE ignorando acentos', () => {
    const cities = [
      { name: 'Ipaumirim', ibge: '2305803' },
      { name: 'Icó', ibge: '2305506' },
    ];
    expect(findCity(cities, 'ico')?.ibge).toBe('2305506');
    expect(findCity(cities, '  IPAUMIRIM ')?.name).toBe('Ipaumirim');
    expect(findCity(cities, 'Ipaumirimasdasd')).toBeUndefined();
    expect(normalizeName("Sant'Ana do Livramento")).toBe('sant ana do livramento');
  });
});
