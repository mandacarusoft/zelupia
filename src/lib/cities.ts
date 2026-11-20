// Cidades exibidas mesmo antes de o banco responder (ou se ele estiver fora do ar).
export const DEFAULT_CITY = 'Ipaumirim';
export const DEFAULT_STATE = 'CE';
export const FALLBACK_CITIES = ['Ipaumirim', 'Lavras da Mangabeira', 'Icó'];

const STORAGE_KEY = 'zelupia:city';

export type CityOption = { city: string; state_code: string };

/** Junta as cidades padrão com as do banco, sem repetir, em ordem alfabética pt-BR. */
export function mergeCities(fromDatabase: CityOption[] | null | undefined): CityOption[] {
  const byName = new Map<string, CityOption>();
  for (const city of FALLBACK_CITIES) byName.set(city, { city, state_code: DEFAULT_STATE });
  for (const item of fromDatabase ?? []) byName.set(item.city, item);
  return [...byName.values()].sort((a, b) => a.city.localeCompare(b.city, 'pt-BR'));
}

/** Última cidade escolhida neste navegador; o armazenamento pode estar bloqueado. */
export function loadSavedCity(): string {
  try {
    return window.localStorage.getItem(STORAGE_KEY) || DEFAULT_CITY;
  } catch {
    return DEFAULT_CITY;
  }
}

export function saveCity(city: string) {
  try {
    window.localStorage.setItem(STORAGE_KEY, city);
  } catch {
    // Preferência apenas de conveniência; ignorar se o navegador bloquear.
  }
}
