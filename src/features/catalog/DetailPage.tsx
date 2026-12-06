import { useEffect, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { ArrowLeft, MapPin, Sparkles } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import type { Database } from '../../types/database';
import { money } from './catalog';
import { reportError } from '../../lib/errors';
import { spaceImageUrl } from '../../lib/images';
import { SpaceAvatar } from '../../components/SpaceAvatar';
import { BookingPanel } from '../booking/BookingPanel';
import { ShareButton } from '../../components/ShareButton';
import { spaceUrl } from '../../lib/space-url';

type Space = Omit<Database['public']['Tables']['establishments']['Row'], 'deleted_at' | 'deleted_by'>;
type Service = Pick<
  Database['public']['Tables']['services']['Row'],
  'id' | 'name' | 'price_cents' | 'duration_minutes' | 'buffer_minutes'
>;
type Professional = Pick<
  Database['public']['Tables']['professionals']['Row'],
  'id' | 'display_name' | 'bio' | 'photo_path'
>;
type Details = {
  space: Space | null;
  services: Service[];
  professionals: Professional[];
  loading: boolean;
  error: boolean;
};
export function DetailPage() {
  const { id } = useParams();
  const navigate = useNavigate();
  const [attempt, setAttempt] = useState(0);
  const [details, setDetails] = useState<Details>({
    space: null,
    services: [],
    professionals: [],
    loading: true,
    error: false,
  });
  useEffect(() => {
    const controller = new AbortController();
    async function load() {
      setDetails({ space: null, services: [], professionals: [], loading: true, error: false });
      try {
        const client = requireSupabase();
        const space = await client
          .from('establishments')
          .select(
            'id,slug,name,category_id,description,city,state_code,neighborhood,timezone,image_path,cover_path,logo_path,published,is_demo,created_at,review_status,cancellation_notice_minutes,postal_code,ibge_code,street,street_number,payment_methods',
          )
          .eq('slug', id ?? '')
          .eq('published', true)
          .abortSignal(controller.signal)
          .maybeSingle();
        if (space.error) throw space.error;
        if (!space.data) {
          // Link antigo (já compartilhado antes de o espaço ganhar o link amigável ou trocar de link).
          const current = await client.rpc('resolve_space_slug', { p_slug: id ?? '' });
          if (current.data && current.data !== id && !controller.signal.aborted) {
            navigate(`/espacos/${current.data}`, { replace: true });
            return;
          }
          if (!controller.signal.aborted)
            setDetails({ space: null, services: [], professionals: [], loading: false, error: false });
          return;
        }
        const [services, professionals] = await Promise.all([
          client
            .from('services')
            .select('id,name,price_cents,duration_minutes,buffer_minutes')
            .eq('establishment_id', space.data.id)
            .eq('active', true)
            .order('name')
            .limit(100)
            .abortSignal(controller.signal),
          client
            .from('professionals')
            .select('id,display_name,bio,photo_path')
            .eq('establishment_id', space.data.id)
            .eq('active', true)
            .order('display_name')
            .limit(100)
            .abortSignal(controller.signal),
        ]);
        if (services.error || professionals.error) throw services.error ?? professionals.error;
        if (!controller.signal.aborted)
          setDetails({
            space: space.data,
            services: services.data ?? [],
            professionals: professionals.data ?? [],
            loading: false,
            error: false,
          });
      } catch (cause) {
        if (controller.signal.aborted) return;
        reportError(`Falha ao carregar o espaço "${id}"`, cause);
        setDetails({ space: null, services: [], professionals: [], loading: false, error: true });
      }
    }
    void load();
    return () => controller.abort();
  }, [id, attempt, navigate]);
  return (
    <section className="detail-page">
      <Link className="back-link" to="/">
        <ArrowLeft size={17} /> Voltar para os espaços
      </Link>
      {details.loading ? (
        <p role="status">Carregando espaço…</p>
      ) : details.error ? (
        <div className="empty-state" role="alert">
          <h1>Não foi possível carregar o espaço</h1>
          <p>Verifique sua conexão e tente novamente em instantes.</p>
          <button className="primary-button" onClick={() => setAttempt(attempt + 1)}>
            Tentar novamente
          </button>
        </div>
      ) : !details.space ? (
        <div className="empty-state">
          <h1>Espaço não encontrado</h1>
          <p>Ele pode não estar publicado.</p>
        </div>
      ) : (
        <>
          <header className="detail-hero">
            <img
              className="detail-cover"
              src={spaceImageUrl(details.space.cover_path) ?? details.space.image_path}
              alt={details.space.cover_path ? `Capa de ${details.space.name}` : 'Imagem ilustrativa do espaço'}
            />
            <div className="detail-identity">
              <SpaceAvatar name={details.space.name} logoPath={details.space.logo_path} size="large" />
              <div>
                <span className="eyebrow">
                  {details.space.is_demo ? 'ESPAÇO DEMONSTRATIVO' : 'CONHEÇA ESTE ESPAÇO'}
                </span>
                <h1>{details.space.name}</h1>
                <p className="detail-location">
                  <MapPin size={17} />{' '}
                  {details.space.street ? `${details.space.street}, ${details.space.street_number ?? 'S/N'} · ` : ''}
                  {details.space.neighborhood}, {details.space.city} · {details.space.state_code}
                </p>
              </div>
              <div className="detail-share">
                <ShareButton
                  url={spaceUrl(details.space.slug)}
                  title={details.space.name}
                  text={`Agende seu horário no ${details.space.name} pelo Zelupia:`}
                />
              </div>
            </div>
          </header>
          <div className="detail-layout">
            <div>
              <p>{details.space.description}</p>
              <h2>Um cuidado para cada momento</h2>
              <ul className="service-list">
                {details.services.map((service) => (
                  <li key={service.id}>
                    <span>
                      <Sparkles size={17} />
                      {service.name} · {service.duration_minutes} min
                    </span>
                    <strong>{money(service.price_cents)}</strong>
                  </li>
                ))}
              </ul>
              {!details.services.length && <p>Este espaço ainda não cadastrou serviços.</p>}
              <h2>Profissionais</h2>
              <ul className="service-list">
                {details.professionals.map((professional) => (
                  <li key={professional.id}>{professional.display_name}</li>
                ))}
              </ul>
            </div>
            <BookingPanel
              key={details.space.id}
              spaceId={details.space.id}
              spaceName={details.space.name}
              services={details.services}
              professionals={details.professionals}
              timezone={details.space.timezone}
              notice={details.space.cancellation_notice_minutes}
              paymentMethods={details.space.payment_methods}
            />
          </div>
        </>
      )}
    </section>
  );
}
