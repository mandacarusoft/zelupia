import { useRef, useState, type FormEvent } from 'react';
import { Link } from 'react-router-dom';
import { Camera, Clock3, KeyRound, Pencil, Plus, Scissors, ShieldCheck, Trash2, Users, X } from 'lucide-react';
import type { Database } from '../../types/database';
import { requireSupabase } from '../../lib/supabase';
import { useAuth } from '../auth/auth-context';
import { useRemote } from '../../lib/useRemote';
import { friendlyError } from '../../lib/errors';
import { minuteLabel } from '../../lib/dates';
import { buildDayHours } from '../../lib/hours';
import { MarketingConsent } from '../legal/ConsentFields';
import { SpaceImages } from './SpaceImages';
import { money } from '../catalog/catalog';
import { RemoteState } from '../../components/RemoteState';
import { Pager } from './PlatformPages';
import { ProfessionalAccess } from './TeamPage';
import { useTeam } from './useTeam';
import { AddressFields } from '../../components/AddressFields';
import { readAddress } from '../../lib/address';
import { ImageCropper } from '../../components/ImageCropper';
import { validateImageFile, type CropRect } from '../../lib/image-crop';
import { publicImageUrl, removeProfessionalPhoto, uploadProfessionalPhoto } from '../../lib/images';
import { CategoryIcon } from '../../components/CategoryIcon';
import { ShareButton } from '../../components/ShareButton';
import { spaceUrl } from '../../lib/space-url';
import { iconTint } from '../../lib/category-style';

type Space = Pick<
  Database['public']['Tables']['establishments']['Row'],
  | 'id'
  | 'name'
  | 'slug'
  | 'description'
  | 'category_id'
  | 'city'
  | 'neighborhood'
  | 'state_code'
  | 'postal_code'
  | 'ibge_code'
  | 'street'
  | 'street_number'
  | 'timezone'
  | 'cancellation_notice_minutes'
  | 'published'
  | 'image_path'
  | 'cover_path'
  | 'logo_path'
>;
type Service = Database['public']['Tables']['services']['Row'];
type Professional = Database['public']['Tables']['professionals']['Row'];
type Category = Pick<Database['public']['Tables']['categories']['Row'], 'id' | 'name' | 'icon' | 'color'>;
function useCategories() {
  return useRemote('management:categories', async (signal) => {
    const result = await requireSupabase()
      .from('categories')
      .select('id,name,icon,color')
      .eq('active', true)
      .order('display_order')
      .limit(100)
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
}
/** Ícone da categoria no círculo com a cor escolhida pela administração. */
function CategoryBadge({ category, size = 18 }: { category?: Category; size?: number }) {
  return (
    <span
      className="category-badge"
      style={category ? { background: category.color, color: iconTint(category.color) } : undefined}
    >
      <CategoryIcon name={category?.icon} size={size} />
    </span>
  );
}
function CategorySelect({ categories, value }: { categories: Category[]; value?: string }) {
  const [selected, setSelected] = useState(value ?? '');
  const current = categories.find((item) => item.id === selected) ?? categories[0];
  return (
    <label>
      Categoria
      <span className="category-select">
        <CategoryBadge category={current} size={20} />
        <select name="category" defaultValue={value} required onChange={(event) => setSelected(event.target.value)}>
          {categories.map((item) => (
            <option key={item.id} value={item.id}>
              {item.name}
            </option>
          ))}
        </select>
      </span>
    </label>
  );
}

/** Link público do espaço: editar, copiar e compartilhar. */
function SpaceLink({ space, canManage, saved }: { space: Space; canManage: boolean; saved: () => void }) {
  const [value, setValue] = useState(space.slug);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const prefix = `${window.location.host}/espacos/`;
  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const slug = value.trim().toLowerCase();
    if (slug === space.slug) return;
    setBusy(true);
    setError('');
    setMessage('');
    try {
      const result = await requireSupabase().rpc('set_space_slug', { p_space: space.id, p_slug: slug });
      if (result.error) throw result.error;
      setValue(result.data);
      setMessage('Link salvo. O link antigo continua funcionando e leva para o novo.');
      saved();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  return (
    <form className="space-link surface" onSubmit={save} noValidate>
      <strong>Link do seu espaço</strong>
      <p className="field-caption">
        Divulgue no Instagram, no WhatsApp e na bio. Seus clientes agendam direto por ele.
      </p>
      <div className="space-link-row">
        <label className="space-link-field">
          <span>{prefix}</span>
          <input
            value={value}
            onChange={(event) => {
              setValue(event.target.value.toLowerCase().replace(/[^a-z0-9-]/g, ''));
              setMessage('');
              setError('');
            }}
            disabled={!canManage || busy}
            maxLength={60}
            aria-label="Final do link do espaço"
          />
        </label>
        {canManage && value.trim() !== space.slug && (
          <button className="primary-button small" disabled={busy}>
            {busy ? 'Salvando…' : 'Salvar link'}
          </button>
        )}
        <ShareButton
          url={spaceUrl(space.slug)}
          title={space.name}
          text={`Agende seu horário no ${space.name} pelo Zelupia:`}
        />
      </div>
      {error && (
        <div className="notice error" role="alert">
          {error}
        </div>
      )}
      {message && (
        <div className="notice success" role="status">
          {message}
        </div>
      )}
    </form>
  );
}

export function ServicesPage({ space, canManage }: { space: Space; canManage: boolean }) {
  const auth = useAuth();
  const [page, setPage] = useState(0);
  const [editing, setEditing] = useState<Service | 'new' | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const categories = useCategories();
  const services = useRemote(`services:${auth.session?.user.id}:${space.id}:${page}`, async (signal) => {
    const result = await requireSupabase()
      .from('services')
      .select('id,establishment_id,category_id,name,description,price_cents,duration_minutes,buffer_minutes,active', {
        count: 'exact',
      })
      .eq('establishment_id', space.id)
      .order('name')
      .order('id')
      .range(page * 20, page * 20 + 19)
      .abortSignal(signal);
    if (result.error) throw result.error;
    return { rows: result.data, total: result.count ?? 0 };
  });
  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    setBusy(true);
    setError('');
    try {
      const price = String(form.get('price')).replace(',', '.');
      const match = /^(\d{1,6})(?:\.(\d{1,2}))?$/.exec(price);
      if (!match) throw new Error('Informe um valor válido com até duas casas decimais.');
      const cents = Number(match[1]) * 100 + Number((match[2] ?? '').padEnd(2, '0'));
      const result = await requireSupabase().rpc('save_service', {
        p_space: space.id,
        p_id: editing && editing !== 'new' ? editing.id : null!,
        p_name: String(form.get('name')),
        p_category: String(form.get('category')),
        p_price: cents,
        p_duration: Number(form.get('duration')),
        p_buffer: Number(form.get('buffer')),
        p_active: form.get('active') === 'on',
      });
      if (result.error) throw result.error;
      setEditing(null);
      setMessage('Serviço salvo. Os agendamentos existentes preservam seus valores originais.');
      services.reload();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  const item = editing && editing !== 'new' ? editing : null;
  return (
    <section className="surface table-surface">
      <div className="panel-heading">
        <div>
          <h2>Cuidados que você oferece</h2>
          <p>Preços, duração e intervalo entre atendimentos. Inative para preservar o histórico.</p>
        </div>
        {canManage && (
          <button
            className="primary-button"
            onClick={() => {
              setEditing('new');
              setError('');
            }}
          >
            <Plus size={16} /> Novo serviço
          </button>
        )}
      </div>
      {message && (
        <div className="notice success" role="status">
          {message}
        </div>
      )}
      {editing && canManage && (
        <form className="editor-form app-form" onSubmit={save} key={item?.id ?? 'new'}>
          <div className="inline-heading">
            <h3>{item ? 'Editar serviço' : 'Novo serviço'}</h3>
            <button
              className="icon-button"
              aria-label="Fechar formulário"
              type="button"
              onClick={() => setEditing(null)}
            >
              <X size={18} />
            </button>
          </div>
          <label>
            Nome do serviço
            <input
              name="name"
              required
              minLength={2}
              maxLength={120}
              defaultValue={item?.name ?? ''}
              placeholder="Ex.: Corte e finalização"
            />
          </label>
          <CategorySelect categories={categories.data ?? []} value={item?.category_id ?? space.category_id} />
          <div className="form-columns three">
            <label>
              Preço (R$)
              <input
                name="price"
                inputMode="decimal"
                data-mask="money"
                defaultValue={item ? (item.price_cents / 100).toFixed(2).replace('.', ',') : ''}
                required
                pattern="[0-9]+([.,][0-9]{1,2})?"
                data-pattern-message="Use um valor como 35 ou 35,90."
                placeholder="0,00"
              />
            </label>
            <label>
              Duração (min)
              <input
                name="duration"
                type="number"
                inputMode="numeric"
                required
                min={5}
                max={720}
                step={1}
                defaultValue={item?.duration_minutes ?? 30}
              />
            </label>
            <label>
              Intervalo (min)
              <input
                name="buffer"
                type="number"
                inputMode="numeric"
                required
                min={0}
                max={120}
                step={1}
                defaultValue={item?.buffer_minutes ?? 0}
              />
            </label>
          </div>
          <label className="check-label">
            <input name="active" type="checkbox" defaultChecked={item?.active ?? true} /> Serviço ativo para novos
            agendamentos
          </label>
          {error && (
            <div className="notice error" role="alert">
              {error}
            </div>
          )}
          <button className="primary-button" disabled={busy || categories.loading}>
            {busy ? 'Salvando…' : 'Salvar serviço'}
          </button>
        </form>
      )}
      <RemoteState
        loading={services.loading || categories.loading}
        error={services.error || categories.error}
        retry={() => {
          services.reload();
          categories.reload();
        }}
      />
      <div className="table-scroll">
        <table className="data-table">
          <thead>
            <tr>
              <th>Serviço</th>
              <th>Preço</th>
              <th>Duração</th>
              <th>Intervalo</th>
              <th>Situação</th>
              {canManage && <th />}
            </tr>
          </thead>
          <tbody>
            {services.data?.rows.map((service) => (
              <tr key={service.id}>
                <td>
                  <div className="table-identity">
                    <CategoryBadge
                      category={categories.data?.find((category) => category.id === service.category_id)}
                    />
                    <div>
                      <strong>{service.name}</strong>
                      <small>{categories.data?.find((category) => category.id === service.category_id)?.name}</small>
                    </div>
                  </div>
                </td>
                <td>
                  <strong>{money(service.price_cents)}</strong>
                </td>
                <td>{service.duration_minutes} min</td>
                <td>{service.buffer_minutes} min</td>
                <td>
                  <span className={`status-badge ${service.active ? 'approved' : 'cancelled'}`}>
                    {service.active ? 'Ativo' : 'Inativo'}
                  </span>
                </td>
                {canManage && (
                  <td>
                    <button
                      className="text-button"
                      onClick={() => {
                        setEditing(service);
                        setError('');
                      }}
                    >
                      <Pencil size={14} /> Editar
                    </button>
                  </td>
                )}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {services.data && !services.data.rows.length && (
        <div className="dashboard-empty">
          <Scissors size={32} />
          <h3>Seu primeiro serviço começa aqui.</h3>
          <p>Cadastre o nome, o valor e a duração para disponibilizá-lo na agenda.</p>
        </div>
      )}
      {services.data && <Pager page={page} total={services.data.total} onChange={setPage} />}
    </section>
  );
}

export function ProfessionalsPage({ space, canManage }: { space: Space; canManage: boolean }) {
  const auth = useAuth();
  const [page, setPage] = useState(0);
  const [editing, setEditing] = useState<Professional | 'new' | null>(null);
  const [photo, setPhoto] = useState<{ file: File; crop: CropRect | null } | null>(null);
  const [removePhoto, setRemovePhoto] = useState(false);
  const photoInput = useRef<HTMLInputElement>(null);
  const team = useTeam(space.id, true);
  function openEditor(target: Professional | 'new') {
    setEditing(target);
    setPhoto(null);
    setRemovePhoto(false);
    setError('');
  }
  function choosePhoto(file: File | undefined) {
    if (photoInput.current) photoInput.current.value = '';
    if (!file) return;
    const problem = validateImageFile(file);
    if (problem) {
      setError(problem);
      return;
    }
    setError('');
    setRemovePhoto(false);
    setPhoto({ file, crop: null });
  }
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const data = useRemote(`professionals:${auth.session?.user.id}:${space.id}:${page}`, async (signal) => {
    const [professionals, services] = await Promise.all([
      requireSupabase()
        .from('professionals')
        .select('id,establishment_id,display_name,bio,active,photo_path,professional_services(service_id)', {
          count: 'exact',
        })
        .eq('establishment_id', space.id)
        .order('display_name')
        .order('id')
        .range(page * 20, page * 20 + 19)
        .abortSignal(signal),
      requireSupabase()
        .from('services')
        .select('id,name,active')
        .eq('establishment_id', space.id)
        .order('name')
        .limit(100)
        .abortSignal(signal),
    ]);
    if (professionals.error || services.error) throw professionals.error ?? services.error;
    return {
      professionals: professionals.data,
      total: professionals.count ?? 0,
      services: services.data,
      assignments: professionals.data.flatMap((person) =>
        person.professional_services.map((assignment) => ({
          professional_id: person.id,
          service_id: assignment.service_id,
        })),
      ),
    };
  });
  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().rpc('save_professional', {
        p_space: space.id,
        p_id: editing && editing !== 'new' ? editing.id : null!,
        p_name: String(form.get('name')),
        p_bio: String(form.get('bio')),
        p_active: form.get('active') === 'on',
        p_services: form.getAll('services').map(String),
      });
      if (result.error) throw result.error;
      const professionalId = result.data;
      // Foto enviada depois do cadastro: precisa do id do profissional.
      let photoError = '';
      try {
        if (photo?.crop) await uploadProfessionalPhoto(space.id, professionalId, photo.file, photo.crop);
        else if (removePhoto) await removeProfessionalPhoto(professionalId);
      } catch (cause) {
        photoError = friendlyError(cause);
      }
      setEditing(null);
      setPhoto(null);
      setRemovePhoto(false);
      setMessage(
        photoError
          ? `Profissional salvo, mas a foto não foi atualizada: ${photoError} Abra "Editar profissional" para tentar de novo.`
          : 'Profissional e serviços atualizados.',
      );
      data.reload();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  const item = editing && editing !== 'new' ? editing : null;
  return (
    <section className="surface table-surface">
      <div className="panel-heading">
        <div>
          <h2>Quem faz o cuidado acontecer</h2>
          <p>Profissionais não precisam de login para atender. Associe os serviços de cada pessoa.</p>
        </div>
        {canManage && (
          <button className="primary-button" onClick={() => openEditor('new')}>
            <Plus size={16} /> Novo profissional
          </button>
        )}
      </div>
      {message && (
        <div className="notice success" role="status">
          {message}
        </div>
      )}
      {editing && canManage && (
        <form className="editor-form app-form" onSubmit={save} key={item?.id ?? 'new'}>
          <div className="inline-heading">
            <h3>{item ? 'Editar profissional' : 'Novo profissional'}</h3>
            <button
              type="button"
              className="icon-button"
              aria-label="Fechar formulário"
              onClick={() => setEditing(null)}
            >
              <X size={18} />
            </button>
          </div>
          <div className="professional-photo-field">
            <span className="field-label">Foto de perfil</span>
            {photo ? (
              <>
                <ImageCropper
                  key={`${photo.file.name}:${photo.file.lastModified}:${photo.file.size}`}
                  file={photo.file}
                  onChange={(crop) => setPhoto({ file: photo.file, crop })}
                />
                <p className="field-caption">
                  Arraste a foto e ajuste o zoom até o rosto ficar no centro do círculo. Ela será salva junto com o
                  profissional, já reduzida e otimizada.
                </p>
              </>
            ) : (
              <div className="professional-photo-current">
                <span className="professional-avatar large">
                  {item?.photo_path && !removePhoto ? (
                    <img src={publicImageUrl(item.photo_path) ?? ''} alt={`Foto de ${item.display_name}`} />
                  ) : (
                    <Users size={30} />
                  )}
                </span>
                <p className="field-caption">
                  JPG, PNG ou WebP. Você escolhe o enquadramento; salvamos uma versão leve (400×400).
                </p>
              </div>
            )}
            <div className="row-actions">
              <button type="button" className="secondary-button" onClick={() => photoInput.current?.click()}>
                <Camera size={16} /> {photo || item?.photo_path ? 'Trocar foto' : 'Escolher foto'}
              </button>
              {photo && (
                <button type="button" className="text-button" onClick={() => setPhoto(null)}>
                  Cancelar troca
                </button>
              )}
              {!photo && item?.photo_path && !removePhoto && (
                <button type="button" className="text-button danger-text" onClick={() => setRemovePhoto(true)}>
                  <Trash2 size={15} /> Remover foto
                </button>
              )}
              {removePhoto && (
                <button type="button" className="text-button" onClick={() => setRemovePhoto(false)}>
                  Desfazer remoção
                </button>
              )}
            </div>
            <input
              ref={photoInput}
              type="file"
              accept="image/jpeg,image/png,image/webp"
              hidden
              onChange={(event) => choosePhoto(event.target.files?.[0])}
            />
          </div>
          <label>
            Nome
            <input name="name" required minLength={2} maxLength={120} defaultValue={item?.display_name ?? ''} />
          </label>
          <label>
            Apresentação
            <textarea name="bio" maxLength={1000} rows={3} defaultValue={item?.bio ?? ''} />
          </label>
          <fieldset className="checkbox-group">
            <legend>Serviços realizados</legend>
            {data.data?.services.map((service) => (
              <label className="check-label" key={service.id}>
                <input
                  type="checkbox"
                  name="services"
                  value={service.id}
                  defaultChecked={data.data!.assignments.some(
                    (assignment) => assignment.professional_id === item?.id && assignment.service_id === service.id,
                  )}
                />
                {service.name}
                {service.active ? '' : ' (inativo)'}
              </label>
            ))}
            {!data.data?.services.length && <p>Cadastre serviços antes de associá-los ao profissional.</p>}
          </fieldset>
          <label className="check-label">
            <input name="active" type="checkbox" defaultChecked={item?.active ?? true} /> Profissional ativo
          </label>
          {error && (
            <div className="notice error" role="alert">
              {error}
            </div>
          )}
          <button className="primary-button" disabled={busy}>
            {busy ? 'Salvando…' : 'Salvar profissional'}
          </button>
        </form>
      )}
      {editing && canManage && !item && (
        <p className="field-caption">Depois de salvar, abra "Editar profissional" para liberar o acesso ao sistema.</p>
      )}
      {editing && item && (
        <ProfessionalAccess
          key={`access:${item.id}`}
          professional={item}
          member={team.data?.find((member) => member.professional_id === item.id) ?? null}
          canEdit={canManage}
          isMe={Boolean(
            team.data?.some((member) => member.user_id === auth.session?.user.id && member.professional_id),
          )}
          changed={(text) => {
            setMessage(text);
            setEditing(null);
            team.reload();
          }}
        />
      )}
      <RemoteState loading={data.loading} error={data.error} retry={data.reload} />
      <div className="professional-grid">
        {data.data?.professionals.map((person) => (
          <article className="professional-card" key={person.id}>
            <div className="inline-heading">
              <span className="professional-avatar">
                {person.photo_path ? (
                  <img src={publicImageUrl(person.photo_path) ?? ''} alt={`Foto de ${person.display_name}`} />
                ) : (
                  <Users size={24} />
                )}
              </span>
              <span className={`status-badge ${person.active ? 'approved' : 'cancelled'}`}>
                {person.active ? 'Ativo' : 'Inativo'}
              </span>
            </div>
            <h3>{person.display_name}</h3>
            {team.data?.some((member) => member.professional_id === person.id) && (
              <small className="access-badge">
                <KeyRound size={13} /> Acessa o painel
              </small>
            )}
            <p>{person.bio || 'Apresentação ainda não preenchida.'}</p>
            <div className="service-tags">
              {data
                .data!.services.filter((service) =>
                  data.data!.assignments.some(
                    (assignment) => assignment.professional_id === person.id && assignment.service_id === service.id,
                  ),
                )
                .map((service) => (
                  <span key={service.id}>{service.name}</span>
                ))}
            </div>
            {canManage && (
              <button className="text-button" onClick={() => openEditor(person)}>
                <Pencil size={14} /> Editar profissional
              </button>
            )}
          </article>
        ))}
      </div>
      {data.data && !data.data.professionals.length && (
        <div className="dashboard-empty">
          <Users size={32} />
          <h3>Vamos conhecer sua equipe?</h3>
          <p>Cadastre os profissionais e associe os serviços realizados.</p>
        </div>
      )}
      {data.data && <Pager page={page} total={data.data.total} onChange={setPage} />}
    </section>
  );
}

const weekdays = ['Domingo', 'Segunda-feira', 'Terça-feira', 'Quarta-feira', 'Quinta-feira', 'Sexta-feira', 'Sábado'];
export function HoursPage({
  space,
  canManage,
  onlyProfessional = null,
}: {
  space: Space;
  canManage: boolean;
  /** "Meus horários": mostra só este profissional, sem edição. */
  onlyProfessional?: string | null;
}) {
  const auth = useAuth();
  const [professional, setProfessional] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const [confirmId, setConfirmId] = useState('');
  const professionals = useRemote(`hours-professionals:${auth.session?.user.id}:${space.id}`, async (signal) => {
    const result = await requireSupabase()
      .from('professionals')
      .select('id,display_name,active')
      .eq('establishment_id', space.id)
      .order('display_name')
      .limit(100)
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
  const selected = onlyProfessional || professional || professionals.data?.[0]?.id || '';
  const periods = useRemote(`hours:${auth.session?.user.id}:${space.id}:${selected}`, async (signal) => {
    if (!selected) return [];
    const result = await requireSupabase()
      .from('weekly_availability')
      .select('id,establishment_id,professional_id,weekday,start_minute,end_minute')
      .eq('establishment_id', space.id)
      .eq('professional_id', selected)
      .order('weekday')
      .order('start_minute')
      .limit(100)
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
  const [day, setDay] = useState({
    weekday: 1,
    start: '08:00',
    hasBreak: true,
    breakStart: '12:00',
    breakEnd: '13:00',
    end: '18:00',
  });
  // Ao escolher o dia, preenche com o expediente já cadastrado (se houver) para facilitar a edição.
  // Os horários do almoço ficam guardados mesmo com a caixa desmarcada, para voltar com um clique.
  function chooseWeekday(weekday: number) {
    const existing = periods.data?.filter((period) => period.weekday === weekday) ?? [];
    if (existing.length === 0) return setDay((current) => ({ ...current, weekday }));
    const first = existing[0];
    const last = existing[existing.length - 1];
    const hasBreak = existing.length > 1;
    setDay((current) => ({
      weekday,
      start: minuteLabel(first.start_minute),
      hasBreak,
      breakStart: hasBreak ? minuteLabel(first.end_minute) : current.breakStart,
      breakEnd: hasBreak ? minuteLabel(last.start_minute) : current.breakEnd,
      end: last.end_minute === 1440 ? '00:00' : minuteLabel(last.end_minute),
    }));
  }
  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy || !selected) return;
    setMessage('');
    const built = day.hasBreak
      ? buildDayHours(day.start, day.breakStart, day.breakEnd, day.end)
      : buildDayHours(day.start, '', '', day.end);
    if ('error' in built) return setError(built.error);
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().rpc('save_day_hours', {
        p_professional: selected,
        p_weekday: day.weekday,
        p_start: built.hours.start,
        // Os tipos gerados não marcam argumentos opcionais; o banco aceita null (dia sem almoço).
        p_break_start: built.hours.breakStart as number,
        p_break_end: built.hours.breakEnd as number,
        p_end: built.hours.end,
      });
      if (result.error) throw result.error;
      setMessage(`Expediente de ${weekdays[day.weekday]} salvo.`);
      periods.reload();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  async function remove(id: string) {
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().rpc('save_hours', {
        p_professional: selected,
        p_id: id,
        p_weekday: 0,
        p_start: 0,
        p_end: 1,
        p_remove: true,
      });
      if (result.error) throw result.error;
      setConfirmId('');
      setMessage('Período removido. Reservas existentes foram preservadas.');
      periods.reload();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  return (
    <section className="surface table-surface">
      <div className="panel-heading">
        <div>
          <h2>{onlyProfessional ? 'Seus horários de atendimento' : 'Uma agenda que respeita seu tempo'}</h2>
          <p>
            {onlyProfessional
              ? 'Somente consulta. Se precisar mudar algum horário, fale com o dono do espaço.'
              : `Horários recorrentes por profissional. Fuso do espaço: ${space.timezone}.`}
          </p>
        </div>
        <Clock3 size={24} />
      </div>
      <div className="table-toolbar" hidden={Boolean(onlyProfessional)}>
        <label>
          Profissional
          <select
            value={selected}
            onChange={(event) => {
              setProfessional(event.target.value);
              setConfirmId('');
            }}
          >
            {professionals.data?.map((person) => (
              <option key={person.id} value={person.id}>
                {person.display_name}
                {person.active ? '' : ' (inativo)'}
              </option>
            ))}
          </select>
        </label>
      </div>
      {error && (
        <div className="notice error" role="alert">
          {error}
        </div>
      )}
      {message && (
        <div className="notice success" role="status">
          {message}
        </div>
      )}
      <RemoteState
        loading={professionals.loading || periods.loading}
        error={professionals.error || periods.error}
        retry={() => {
          professionals.reload();
          periods.reload();
        }}
      />
      {!professionals.loading && !professionals.data?.length && (
        <div className="dashboard-empty">Cadastre um profissional antes de configurar horários.</div>
      )}
      {selected && (
        <div className="weekly-grid">
          {weekdays.map((name, day) => (
            <article key={day}>
              <strong>{name}</strong>
              {periods.data
                ?.filter((period) => period.weekday === day)
                .map((period) => (
                  <div className="period-row" key={period.id}>
                    <span>
                      {minuteLabel(period.start_minute)} — {minuteLabel(period.end_minute)}
                    </span>
                    {canManage && (
                      <button
                        className="icon-button"
                        aria-label={`Remover período de ${name} às ${minuteLabel(period.start_minute)}`}
                        onClick={() => setConfirmId(period.id)}
                      >
                        <X size={14} />
                      </button>
                    )}
                    {confirmId === period.id && (
                      <div className="inline-confirm">
                        <span>Remover este período?</span>
                        <button className="danger-button" disabled={busy} onClick={() => void remove(period.id)}>
                          Remover
                        </button>
                        <button className="text-button" onClick={() => setConfirmId('')}>
                          Voltar
                        </button>
                      </div>
                    )}
                  </div>
                ))}
              {!periods.data?.some((period) => period.weekday === day) && <small>Sem expediente</small>}
            </article>
          ))}
        </div>
      )}
      {selected && canManage && (
        <form className="editor-form app-form" onSubmit={save}>
          <h3>Expediente do dia</h3>
          <p className="field-caption">
            Informe a entrada e a saída e, se houver, o horário de almoço. Os clientes só verão horários livres dentro
            do expediente, nunca durante o almoço. Salvar substitui o expediente já cadastrado nesse dia; reservas
            confirmadas não são canceladas.
          </p>
          <label>
            Dia da semana
            <select value={day.weekday} onChange={(event) => chooseWeekday(Number(event.target.value))}>
              {weekdays.map((name, index) => (
                <option key={index} value={index}>
                  {name}
                </option>
              ))}
            </select>
          </label>
          <label className="check-label">
            <input
              type="checkbox"
              checked={day.hasBreak}
              onChange={(event) => setDay({ ...day, hasBreak: event.target.checked })}
            />
            Tem horário de almoço
          </label>
          <div className={day.hasBreak ? 'form-columns four' : 'form-columns'}>
            <label>
              Entrada
              <input
                name="day_start"
                type="time"
                required
                value={day.start}
                onChange={(event) => setDay({ ...day, start: event.target.value })}
              />
            </label>
            {day.hasBreak && (
              <>
                <label>
                  Saída para almoço
                  <input
                    name="break_start"
                    type="time"
                    required
                    data-after="day_start"
                    data-after-message="O almoço precisa começar depois da entrada."
                    value={day.breakStart}
                    onChange={(event) => setDay({ ...day, breakStart: event.target.value })}
                  />
                </label>
                <label>
                  Retorno do almoço
                  <input
                    name="break_end"
                    type="time"
                    required
                    data-after="break_start"
                    data-after-message="A volta do almoço precisa ser depois da saída para almoço."
                    value={day.breakEnd}
                    onChange={(event) => setDay({ ...day, breakEnd: event.target.value })}
                  />
                </label>
              </>
            )}
            <label>
              Saída
              <input
                name="day_end"
                type="time"
                required
                data-after={day.hasBreak ? 'break_end' : 'day_start'}
                data-after-message={
                  day.hasBreak
                    ? 'A saída precisa ser depois da volta do almoço.'
                    : 'A saída precisa ser depois da entrada.'
                }
                value={day.end}
                onChange={(event) => setDay({ ...day, end: event.target.value })}
              />
            </label>
          </div>
          <button className="primary-button" disabled={busy}>
            {busy ? 'Salvando…' : 'Salvar expediente'}
          </button>
        </form>
      )}
    </section>
  );
}

export function SettingsPage({ space, canManage, saved }: { space: Space; canManage: boolean; saved: () => void }) {
  const categories = useCategories();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    const address = readAddress(form);
    if (!address.ibge_code) {
      setError('Escolha a cidade na lista oficial do IBGE.');
      return;
    }
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().rpc('save_space', {
        p_id: space.id,
        p_name: String(form.get('name')),
        p_description: String(form.get('description')),
        p_category: String(form.get('category')),
        p_city: address.city,
        p_neighborhood: address.neighborhood,
        p_timezone: String(form.get('timezone')),
        p_notice: Number(form.get('notice')),
      });
      if (result.error) throw result.error;
      const addressResult = await requireSupabase().rpc('save_space_address', {
        p_space: space.id,
        p_postal_code: address.postal_code,
        p_state: address.state_code,
        p_city: address.city,
        p_ibge: address.ibge_code,
        p_neighborhood: address.neighborhood,
        p_street: address.street,
        p_number: address.street_number,
      });
      if (addressResult.error) throw addressResult.error;
      setMessage('Dados do espaço atualizados.');
      saved();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  return (
    <section className="surface settings-surface">
      <div className="panel-heading">
        <div>
          <h2>Seu espaço, do seu jeito</h2>
          <p>Estas informações ajudam clientes a encontrar seu negócio.</p>
        </div>
        {space.published && (
          <Link className="secondary-button" to={`/espacos/${space.slug}`}>
            Ver página pública
          </Link>
        )}
      </div>
      <SpaceLink space={space} canManage={canManage} saved={saved} />
      <SpaceImages space={space} canManage={canManage} changed={saved} />
      <RemoteState loading={categories.loading} error={categories.error} retry={categories.reload} />
      <form className="app-form" onSubmit={save}>
        <fieldset disabled={!canManage || busy}>
          <label>
            Nome do espaço
            <input
              name="name"
              defaultValue={space.name}
              required
              minLength={2}
              maxLength={150}
              pattern=".*[A-Za-zÀ-ÿ].*"
              data-pattern-message="O nome precisa ter letras."
            />
          </label>
          <label>
            Sobre seu negócio
            <textarea name="description" defaultValue={space.description} rows={4} maxLength={2000} />
          </label>
          <CategorySelect categories={categories.data ?? []} value={space.category_id} />
          <AddressFields key={space.id} initial={space} />
          <div className="form-columns">
            <label>
              Fuso horário IANA
              <input name="timezone" list="timezones" defaultValue={space.timezone} required data-validate="timezone" />
              <datalist id="timezones">
                <option>America/Fortaleza</option>
                <option>America/Sao_Paulo</option>
                <option>America/Manaus</option>
                <option>America/Belem</option>
                <option>America/Rio_Branco</option>
              </datalist>
            </label>
            <label>
              Antecedência para cancelar/remarcar (min)
              <input
                name="notice"
                type="number"
                inputMode="numeric"
                min={0}
                max={10080}
                defaultValue={space.cancellation_notice_minutes}
                required
              />
            </label>
          </div>
        </fieldset>
        {error && (
          <div className="notice error" role="alert">
            {error}
          </div>
        )}
        {message && (
          <div className="notice success" role="status">
            {message}
          </div>
        )}
        {canManage && (
          <button className="primary-button" disabled={busy || categories.loading}>
            {busy ? 'Salvando…' : 'Salvar alterações'}
          </button>
        )}
      </form>
      <div className="information">
        <ShieldCheck size={24} />
        <span>
          A publicação do espaço é revisada pela Zelupia. Os atendimentos já confirmados preservam o histórico, mesmo
          quando o catálogo é atualizado.
        </span>
      </div>
      <MarketingSettings spaceId={space.id} canManage={canManage} />
    </section>
  );
}

// Autorização de divulgação: pode ser dada ou retirada a qualquer momento (LGPD, art. 8º, §5º).
function MarketingSettings({ spaceId, canManage }: { spaceId: string; canManage: boolean }) {
  const auth = useAuth();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const consent = useRemote(`marketing:${auth.session?.user.id}:${spaceId}`, async (signal) => {
    const result = await requireSupabase().rpc('space_marketing_consent', { p_space: spaceId }).abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
  async function change(granted: boolean) {
    setBusy(true);
    setError('');
    setMessage('');
    try {
      const result = await requireSupabase().rpc('set_space_marketing_consent', {
        p_space: spaceId,
        p_granted: granted,
      });
      if (result.error) throw result.error;
      setMessage(granted ? 'Divulgação autorizada.' : 'Autorização de divulgação retirada.');
      consent.reload();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  return (
    <div className="app-form marketing-settings">
      <h3>Divulgação do espaço</h3>
      <RemoteState loading={consent.loading} error={consent.error} retry={consent.reload} />
      {consent.data !== null && (
        <div className="consent-box">
          <MarketingConsent
            checked={consent.data}
            onChange={(value) => void change(value)}
            disabled={!canManage || busy}
          />
        </div>
      )}
      {error && (
        <div className="notice error" role="alert">
          {error}
        </div>
      )}
      {message && (
        <div className="notice success" role="status">
          {message}
        </div>
      )}
    </div>
  );
}
