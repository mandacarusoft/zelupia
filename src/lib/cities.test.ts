import { afterEach, describe, expect, it, vi } from 'vitest';
import { DEFAULT_CITY, loadSavedCity, mergeCities, saveCity } from './cities';

describe('Cidades do catálogo', () => {
  afterEach(() => vi.unstubAllGlobals());

  it('junta cidades padrão e do banco sem repetir, em ordem pt-BR', () => {
    const result = mergeCities([
      { city: 'Icó', state_code: 'CE' },
      { city: 'Cajazeiras', state_code: 'PB' },
    ]);
    expect(result.map((item) => item.city)).toEqual(['Cajazeiras', 'Icó', 'Ipaumirim', 'Lavras da Mangabeira']);
    expect(result.find((item) => item.city === 'Cajazeiras')?.state_code).toBe('PB');
  });

  it('funciona sem resposta do banco', () => {
    expect(mergeCities(null)).toHaveLength(3);
  });

  it('lembra a cidade escolhida no navegador', () => {
    const store = new Map<string, string>();
    vi.stubGlobal('window', {
      localStorage: {
        getItem: (key: string) => store.get(key) ?? null,
        setItem: (key: string, value: string) => store.set(key, value),
      },
    });
    expect(loadSavedCity()).toBe(DEFAULT_CITY);
    saveCity('Icó');
    expect(loadSavedCity()).toBe('Icó');
  });

  it('usa a cidade padrão quando o armazenamento está bloqueado', () => {
    vi.stubGlobal('window', {
      localStorage: {
        getItem: () => {
          throw new Error('bloqueado');
        },
        setItem: () => {
          throw new Error('bloqueado');
        },
      },
    });
    expect(() => saveCity('Icó')).not.toThrow();
    expect(loadSavedCity()).toBe(DEFAULT_CITY);
  });
});
