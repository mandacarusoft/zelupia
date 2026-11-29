import { useEffect, useId, useRef, useState } from 'react';
import { CheckCircle2, LoaderCircle, MapPin } from 'lucide-react';
import { UFS, findCity, formatCep, loadCities, lookupCep, onlyDigits, type City } from '../lib/address';

export type AddressValue = {
  postal_code?: string | null;
  state_code?: string | null;
  city?: string | null;
  ibge_code?: string | null;
  neighborhood?: string | null;
  street?: string | null;
  street_number?: string | null;
};

/**
 * Endereço com CEP: ao completar o CEP, preenche UF, cidade, bairro e rua (ViaCEP).
 * A cidade precisa existir na lista oficial do IBGE da UF escolhida.
 */
export function AddressFields({ initial = {} }: { initial?: AddressValue }) {
  const listId = useId();
  const numberRef = useRef<HTMLInputElement>(null);
  const neighborhoodRef = useRef<HTMLInputElement>(null);
  const [cep, setCep] = useState(formatCep(initial.postal_code ?? ''));
  const [uf, setUf] = useState(initial.state_code || 'CE');
  const [city, setCity] = useState(initial.city ?? '');
  const [ibge, setIbge] = useState(initial.ibge_code ?? '');
  const [neighborhood, setNeighborhood] = useState(initial.neighborhood ?? '');
  const [street, setStreet] = useState(initial.street ?? '');
  const [number, setNumber] = useState(initial.street_number ?? '');
  const [cities, setCities] = useState<City[]>([]);
  const [citiesError, setCitiesError] = useState('');
  const [lookup, setLookup] = useState<{ state: 'idle' | 'loading' | 'found' | 'missing' | 'error'; text: string }>({
    state: 'idle',
    text: '',
  });
  const lastCep = useRef(onlyDigits(initial.postal_code ?? ''));

  // Municípios do IBGE da UF selecionada.
  useEffect(() => {
    let alive = true;
    loadCities(uf)
      .then((list) => {
        if (!alive) return;
        setCities(list);
        setCitiesError('');
      })
      .catch(() => alive && setCitiesError('Não foi possível carregar as cidades do IBGE. Confira sua internet.'));
    return () => {
      alive = false;
    };
  }, [uf]);

  // Código IBGE acompanha a cidade digitada/escolhida.
  const matched = findCity(cities, city);
  const cityIbge = matched?.ibge ?? (cities.length ? '' : ibge);

  async function searchCep(value: string) {
    const digits = onlyDigits(value);
    if (digits.length !== 8 || digits === lastCep.current) return;
    lastCep.current = digits;
    setLookup({ state: 'loading', text: 'Buscando endereço…' });
    try {
      const result = await lookupCep(digits);
      if (!result) {
        setLookup({ state: 'missing', text: 'CEP não encontrado. Confira os números ou preencha o endereço.' });
        return;
      }
      setUf(result.uf);
      setCity(result.city);
      if (result.ibge) setIbge(result.ibge);
      setNeighborhood(result.neighborhood);
      setStreet(result.street);
      const general = !result.street;
      setLookup({
        state: 'found',
        text: general
          ? `${result.city}/${result.uf}. Este é um CEP geral da cidade: preencha bairro e rua.`
          : `${result.street}, ${result.neighborhood} · ${result.city}/${result.uf}`,
      });
      window.setTimeout(() => (general ? neighborhoodRef.current : numberRef.current)?.focus(), 0);
    } catch (error) {
      setLookup({ state: 'error', text: (error as Error).message });
    }
  }

  return (
    <fieldset className="address-fields">
      <legend>
        <MapPin size={16} /> Endereço do espaço
      </legend>
      <div className="form-columns">
        <label>
          CEP
          <input
            name="postal_code"
            inputMode="numeric"
            autoComplete="postal-code"
            data-mask="cep"
            data-validate="cep"
            required
            maxLength={9}
            placeholder="63340-000"
            value={cep}
            onChange={(event) => {
              setCep(event.target.value);
              void searchCep(event.target.value);
            }}
            onBlur={(event) => void searchCep(event.target.value)}
          />
          {lookup.state !== 'idle' && (
            <small className={`cep-status ${lookup.state}`} role="status">
              {lookup.state === 'loading' ? (
                <LoaderCircle size={14} className="spin" />
              ) : lookup.state === 'found' ? (
                <CheckCircle2 size={14} />
              ) : null}{' '}
              {lookup.text}
            </small>
          )}
        </label>
        <label>
          Estado (UF)
          <select
            name="state_code"
            required
            value={uf}
            onChange={(event) => {
              setUf(event.target.value);
              setCity('');
              setIbge('');
            }}
          >
            {UFS.map(([code, name]) => (
              <option key={code} value={code}>
                {code} · {name}
              </option>
            ))}
          </select>
        </label>
      </div>
      <div className="form-columns">
        <label>
          Cidade
          <input
            name="city"
            list={listId}
            required
            minLength={2}
            maxLength={100}
            autoComplete="address-level2"
            data-validate="in-list"
            data-list-message={`Escolha uma cidade da lista oficial do IBGE para ${uf}.`}
            placeholder={cities.length ? 'Comece a digitar e escolha na lista' : 'Carregando cidades…'}
            value={city}
            onChange={(event) => setCity(event.target.value)}
            onBlur={() => matched && setCity(matched.name)}
          />
          <datalist id={listId}>
            {cities.map((item) => (
              <option key={item.ibge} value={item.name} />
            ))}
          </datalist>
          {citiesError && <small className="cep-status error">{citiesError}</small>}
        </label>
        <label>
          Bairro
          <input
            ref={neighborhoodRef}
            name="neighborhood"
            required
            minLength={2}
            maxLength={100}
            pattern="[A-Za-zÀ-ÿ0-9 .,'ºª()/-]+"
            data-pattern-message="Use letras, números e espaços."
            autoComplete="address-level3"
            value={neighborhood}
            onChange={(event) => setNeighborhood(event.target.value)}
          />
        </label>
      </div>
      <div className="form-columns address-street">
        <label>
          Rua
          <input
            name="street"
            required
            minLength={2}
            maxLength={150}
            autoComplete="address-line1"
            placeholder="Rua, avenida, travessa…"
            value={street}
            onChange={(event) => setStreet(event.target.value)}
          />
        </label>
        <label>
          Número
          <input
            ref={numberRef}
            name="street_number"
            required
            maxLength={20}
            pattern="([0-9]+[A-Za-z]?(-[0-9A-Za-z]+)?|[Ss]/?[Nn])"
            data-pattern-message="Use o número (ex.: 123 ou 45A) ou S/N."
            autoComplete="address-line2"
            placeholder="123 ou S/N"
            value={number}
            onChange={(event) => setNumber(event.target.value)}
          />
        </label>
      </div>
      <input type="hidden" name="ibge_code" value={cityIbge} />
    </fieldset>
  );
}
