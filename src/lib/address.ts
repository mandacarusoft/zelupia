/**
 * Endereço brasileiro: CEP (ViaCEP, com BrasilAPI de reserva) e municípios oficiais do IBGE.
 * As consultas são feitas pelo navegador, direto nas APIs públicas (sem chave).
 */
export const UFS = [
  ['AC', 'Acre'],
  ['AL', 'Alagoas'],
  ['AP', 'Amapá'],
  ['AM', 'Amazonas'],
  ['BA', 'Bahia'],
  ['CE', 'Ceará'],
  ['DF', 'Distrito Federal'],
  ['ES', 'Espírito Santo'],
  ['GO', 'Goiás'],
  ['MA', 'Maranhão'],
  ['MT', 'Mato Grosso'],
  ['MS', 'Mato Grosso do Sul'],
  ['MG', 'Minas Gerais'],
  ['PA', 'Pará'],
  ['PB', 'Paraíba'],
  ['PR', 'Paraná'],
  ['PE', 'Pernambuco'],
  ['PI', 'Piauí'],
  ['RJ', 'Rio de Janeiro'],
  ['RN', 'Rio Grande do Norte'],
  ['RS', 'Rio Grande do Sul'],
  ['RO', 'Rondônia'],
  ['RR', 'Roraima'],
  ['SC', 'Santa Catarina'],
  ['SP', 'São Paulo'],
  ['SE', 'Sergipe'],
  ['TO', 'Tocantins'],
] as const;

export type CepResult = { cep: string; uf: string; city: string; ibge: string; neighborhood: string; street: string };
export type City = { name: string; ibge: string };

export function onlyDigits(value: string) {
  return value.replace(/\D/g, '');
}

/** 63340000 → 63340-000 */
export function formatCep(value: string) {
  const digits = onlyDigits(value).slice(0, 8);
  return digits.length > 5 ? `${digits.slice(0, 5)}-${digits.slice(5)}` : digits;
}

/** Compara nomes ignorando acentos, maiúsculas e espaços extras. */
export function normalizeName(value: string) {
  return value
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, ' ')
    .trim();
}

export function findCity(cities: City[], name: string): City | undefined {
  const target = normalizeName(name);
  return target ? cities.find((city) => normalizeName(city.name) === target) : undefined;
}

async function getJson(url: string, signal?: AbortSignal) {
  const response = await fetch(url, { signal, headers: { Accept: 'application/json' } });
  if (!response.ok) throw Object.assign(new Error(`HTTP ${response.status}`), { status: response.status });
  return response.json();
}

/** Consulta o CEP. Devolve null quando o CEP não existe. */
export async function lookupCep(cep: string, signal?: AbortSignal): Promise<CepResult | null> {
  const digits = onlyDigits(cep);
  if (digits.length !== 8) return null;
  try {
    const data = await getJson(`https://viacep.com.br/ws/${digits}/json/`, signal);
    if (data.erro) return null;
    return {
      cep: digits,
      uf: data.uf ?? '',
      city: data.localidade ?? '',
      ibge: data.ibge ?? '',
      neighborhood: data.bairro ?? '',
      street: data.logradouro ?? '',
    };
  } catch (error) {
    if (signal?.aborted) throw error;
    // ViaCEP fora do ar: tenta a BrasilAPI (não traz o código IBGE; a cidade é conferida na lista do IBGE).
    try {
      const data = await getJson(`https://brasilapi.com.br/api/cep/v1/${digits}`, signal);
      return {
        cep: digits,
        uf: data.state ?? '',
        city: data.city ?? '',
        ibge: '',
        neighborhood: data.neighborhood ?? '',
        street: data.street ?? '',
      };
    } catch (fallback) {
      if ((fallback as { status?: number }).status === 404) return null;
      throw new Error('Não foi possível consultar o CEP agora. Preencha o endereço manualmente.');
    }
  }
}

const cityCache = new Map<string, Promise<City[]>>();

/** Municípios oficiais do IBGE para a UF (guardados durante a sessão). */
export function loadCities(uf: string): Promise<City[]> {
  const key = uf.toUpperCase();
  if (!/^[A-Z]{2}$/.test(key)) return Promise.resolve([]);
  const stored = sessionStorageGet(`ibge:${key}`);
  if (stored) return Promise.resolve(stored);
  if (!cityCache.has(key)) {
    const request = getJson(
      `https://servicodados.ibge.gov.br/api/v1/localidades/estados/${key}/municipios?orderBy=nome`,
    )
      .then((rows: { id: number; nome: string }[]) => {
        const cities = rows.map((row) => ({ name: row.nome, ibge: String(row.id) }));
        sessionStorageSet(`ibge:${key}`, cities);
        return cities;
      })
      .catch((error) => {
        cityCache.delete(key);
        throw error;
      });
    cityCache.set(key, request);
  }
  return cityCache.get(key)!;
}

function sessionStorageGet(key: string): City[] | null {
  try {
    const value = window.sessionStorage.getItem(key);
    return value ? (JSON.parse(value) as City[]) : null;
  } catch {
    return null;
  }
}
function sessionStorageSet(key: string, value: City[]) {
  try {
    window.sessionStorage.setItem(key, JSON.stringify(value));
  } catch {
    // Armazenamento indisponível (modo privado): segue só com o cache em memória.
  }
}

/** Lê os campos do endereço de um formulário que contém <AddressFields />. */
export function readAddress(form: FormData) {
  return {
    postal_code: onlyDigits(String(form.get('postal_code') ?? '')),
    state_code: String(form.get('state_code') ?? ''),
    city: String(form.get('city') ?? '').trim(),
    ibge_code: String(form.get('ibge_code') ?? ''),
    neighborhood: String(form.get('neighborhood') ?? '').trim(),
    street: String(form.get('street') ?? '').trim(),
    street_number: String(form.get('street_number') ?? '').trim(),
  };
}
