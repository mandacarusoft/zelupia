import { useEffect, useRef, useState } from 'react';
import { Link, useLocation } from 'react-router-dom';
import { SpaceAvatar } from '../../components/SpaceAvatar';
import { spaceImageUrl } from '../../lib/images';
import {
  ArrowDownWideNarrow,
  ArrowRight,
  Check,
  ChevronDown,
  Eye,
  MapPin,
  Paintbrush,
  Scissors,
  Search,
  SlidersHorizontal,
  Sparkles,
  X,
} from 'lucide-react';
import { money } from './catalog';
import { useCatalog } from './useCatalog';
import { SparkMark } from '../../components/SparkMark';

const categoryIcons = { barbearia: Scissors, cabelo: Sparkles, unhas: Paintbrush, sobrancelhas: Eye };
export function CatalogPage({
  city,
  stateCode = 'CE',
  searchMode = false,
}: {
  city: string;
  stateCode?: string;
  /** Página Buscar: só busca, filtros e resultados (sem banner e destaques do Início). */
  searchMode?: boolean;
}) {
  const [query, setQuery] = useState('');
  const [debouncedQuery, setDebouncedQuery] = useState('');
  const [category, setCategory] = useState('');
  const [sort, setSort] = useState('name');
  const [page, setPage] = useState(0);
  const [previousCity, setPreviousCity] = useState(city);
  if (city !== previousCity) {
    setPreviousCity(city);
    setPage(0);
  }
  const input = useRef<HTMLInputElement>(null);
  const location = useLocation();
  useEffect(() => {
    const timer = window.setTimeout(() => {
      setDebouncedQuery(query);
      setPage(0);
    }, 220);
    return () => window.clearTimeout(timer);
  }, [query]);
  useEffect(() => {
    if (location.pathname === '/buscar') input.current?.focus();
  }, [location.pathname]);
  const {
    items: results,
    categories,
    total,
    loading,
    error,
    retry,
  } = useCatalog(city, debouncedQuery, category, sort, page);
  const clear = () => {
    setQuery('');
    setDebouncedQuery('');
    setCategory('');
    setSort('name');
    setPage(0);
  };
  return (
    <>
      <section className={`intro${searchMode ? ' search-intro' : ''}`} aria-labelledby="home-title">
        {searchMode ? (
          <>
            <div className="eyebrow">
              <span /> BUSCAR
            </div>
            <h1 id="home-title">O que você procura hoje?</h1>
            <p>Busque por serviço, nome do espaço ou bairro em {city}.</p>
          </>
        ) : (
          <>
            <div className="eyebrow">
              <span /> UM MOMENTO PARA VOCÊ
            </div>
            <h1 id="home-title">
              Seu próximo cuidado
              <br />
              começa{' '}
              <span className="heading-accent">
                aqui.
                <Sparkles aria-hidden="true" />
              </span>
            </h1>
            <p>Encontre quem cuida de você, pertinho de você.</p>
          </>
        )}
        <div className="search-box">
          <Search aria-hidden="true" size={22} />
          <input
            ref={input}
            aria-label="Buscar serviço, estabelecimento ou categoria"
            placeholder="Qual serviço você procura?"
            maxLength={160}
            value={query}
            onChange={(e) => setQuery(e.target.value)}
          />
          {query && (
            <button className="icon-button" aria-label="Limpar busca" onClick={() => setQuery('')}>
              <X size={18} />
            </button>
          )}
          <span className="search-hint">Seu cuidado começa na busca</span>
        </div>
      </section>
      <section className="category-grid" aria-label="Categorias de serviços">
        {categories.map((item) => {
          const Icon = categoryIcons[item.id as keyof typeof categoryIcons] ?? Sparkles;
          return (
            <button
              key={item.id}
              className={`category ${category === item.id ? 'selected' : ''}`}
              aria-pressed={category === item.id}
              onClick={() => {
                setCategory(category === item.id ? '' : item.id);
                setPage(0);
              }}
            >
              <span className={`category-icon category-${item.id}`}>
                <Icon strokeWidth={1.5} size={32} />
                {category === item.id && (
                  <span className="category-check">
                    <Check size={12} />
                  </span>
                )}
              </span>
              <span>
                <strong>{item.name}</strong>
                <small>{item.description}</small>
              </span>
              <ArrowRight className="category-arrow" size={17} />
            </button>
          );
        })}
      </section>
      {!searchMode && (
        <section className="promo" aria-label="Explore os profissionais">
          <div className="promo-content">
            <span className="promo-label">
              <Sparkles size={13} /> CUIDAR DE VOCÊ FAZ BEM
            </span>
            <h2>
              Um tempo
              <br />
              só para você.
            </h2>
            <p>
              Seu próximo momento de cuidado
              <br className="desktop-break" /> está mais perto do que imagina.
            </p>
            <a className="mint-button" href="#estabelecimentos">
              Encontrar meu cuidado <ArrowRight size={18} />
            </a>
          </div>
          <div className="promo-image">
            <img src="/images/cabelo.webp" alt="Ambiente de salão de beleza" fetchPriority="high" />
            <div className="photo-note">
              <span className="note-icon">
                <Check size={17} />
              </span>
              <span>
                Mais cuidado.
                <br />
                <strong>Mais você.</strong>
              </span>
            </div>
          </div>
          <span className="promo-decoration" aria-hidden="true">
            <SparkMark />
          </span>
        </section>
      )}
      <section id="estabelecimentos" className="catalog-section" aria-labelledby="catalog-title">
        <div className="section-heading">
          <div>
            <span className="eyebrow">DESCUBRA NA SUA CIDADE</span>
            <h2 id="catalog-title">
              Seu cuidado, por perto<span>.</span>
            </h2>
          </div>
          <span className="city-note">
            <MapPin size={15} /> {city}, {stateCode}
          </span>
        </div>
        <div className="filter-row">
          <div className="filter-chips">
            <button className={!category && sort === 'name' ? 'chip chosen' : 'chip'} onClick={clear}>
              Todos os espaços
            </button>
            <span className="chip">Catálogo no PostgreSQL local</span>
          </div>
          <label className="sort-control">
            <ArrowDownWideNarrow size={16} />
            <span className="sr-only">Ordenar estabelecimentos</span>
            <select
              value={sort}
              onChange={(e) => {
                setSort(e.target.value);
                setPage(0);
              }}
            >
              <option value="name">Ordem alfabética</option>
              <option value="price">Menor preço</option>
            </select>
            <ChevronDown size={13} />
          </label>
        </div>
        <p className="result-count" role="status" aria-live="polite">
          {loading
            ? 'Consultando banco local…'
            : `${total} ${total === 1 ? 'espaço encontrado' : 'espaços encontrados'}`}
          <span> · Dados de exemplo armazenados no banco local</span>
        </p>
        {error ? (
          <div className="empty-state" role="alert">
            <h3>Não foi possível carregar o catálogo</h3>
            <p>{error}</p>
            <button className="primary-button" onClick={retry}>
              Tentar novamente
            </button>
          </div>
        ) : loading ? (
          <div className="empty-state" role="status" aria-busy="true">
            <Sparkles size={30} />
            <p>Encontrando seu próximo cuidado…</p>
          </div>
        ) : results.length ? (
          <>
            <div className="establishment-grid">
              {results.map((item) => (
                <Link to={`/espacos/${item.slug}`} className="establishment-card" key={item.id}>
                  <div className="card-photo">
                    <img
                      src={spaceImageUrl(item.cover_path) ?? item.image_path}
                      alt=""
                      loading="lazy"
                      width="480"
                      height="300"
                    />
                    <span className="card-category">{categories.find((c) => c.id === item.category_id)?.name}</span>
                    <span className="card-photo-arrow">
                      <ArrowRight size={18} />
                    </span>
                  </div>
                  <div className="card-body">
                    <div className="card-title">
                      <span className="card-title-name">
                        <SpaceAvatar name={item.name} logoPath={item.logo_path} size="small" />
                        <h3>{item.name}</h3>
                      </span>
                      <span className="rating">{item.is_demo ? 'Exemplo' : 'Conheça'}</span>
                    </div>
                    <p className="card-location">
                      <MapPin size={13} /> {item.neighborhood}, {item.city}
                    </p>
                    <p className="card-description">{item.description}</p>
                    <div className="card-footer">
                      <span className="price">
                        {item.price_cents !== null ? (
                          <>
                            A partir de <strong>{money(item.price_cents)}</strong>
                          </>
                        ) : (
                          'Serviços em breve'
                        )}
                      </span>
                      <span className="availability">
                        Ver serviços <ArrowRight size={13} />
                      </span>
                    </div>
                  </div>
                </Link>
              ))}
            </div>
            {total > 12 && (
              <div className="pagination">
                <button className="chip" disabled={page === 0} onClick={() => setPage(page - 1)}>
                  Anterior
                </button>
                <span>
                  Página {page + 1} de {Math.ceil(total / 12)}
                </span>
                <button className="chip" disabled={(page + 1) * 12 >= total} onClick={() => setPage(page + 1)}>
                  Próxima
                </button>
              </div>
            )}
          </>
        ) : (
          <div className="empty-state">
            <SlidersHorizontal size={32} />
            <h3>Nenhum espaço por aqui ainda</h3>
            <p>Tente outro serviço, categoria ou cidade.</p>
            <button className="primary-button" onClick={clear}>
              Limpar busca e filtros
            </button>
          </div>
        )}
      </section>
      {!searchMode && (
        <aside className="care-note">
          <span className="care-note-icon">
            <Sparkles size={23} />
          </span>
          <div>
            <strong>Pequenos cuidados. Grandes sorrisos.</strong>
            <p>Reserve um tempo para o que faz você se sentir bem.</p>
          </div>
          <span className="care-note-mark" aria-hidden="true">
            <SparkMark />
          </span>
        </aside>
      )}
    </>
  );
}
