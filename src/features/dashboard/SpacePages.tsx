import { useState, type FormEvent } from 'react';
import { Link } from 'react-router-dom';
import { Clock3, Pencil, Plus, Scissors, ShieldCheck, Users, X } from 'lucide-react';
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

type Space = Pick<
  Database['public']['Tables']['establishments']['Row'],
  | 'id'
  | 'name'
  | 'slug'
  | 'description'
  | 'category_id'
  | 'city'
  | 'neighborhood'
  | 'timezone'
  | 'cancellation_notice_minutes'
  | 'published'
  | 'image_path'
  | 'cover_path'
  | 'logo_path'
>;
type Service = Database['public']['Tables']['services']['Row'];
type Professional = Database['public']['Tables']['professionals']['Row'];
type Category = Pick<Database['public']['Tables']['categories']['Row'], 'id' | 'name'>;
function useCategories() {
  return useRemote('management:categories', async (signal) => {
    const result = await requireSupabase()
      .from('categories')
      .select('id,name')
      .eq('active', true)
      .order('display_order')
      .limit(100)
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
}
function CategorySelect({ categories, value }: { categories: Category[]; value?: string }) {
  return (
    <label>
      Categoria
      <select name="category" defaultValue={value} required>
        {categories.map((item) => (
          <option key={item.id} value={item.id}>
            {item.name}
          </option>
        ))}
      </select>
    </label>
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
                defaultValue={item ? (item.price_cents / 100).toFixed(2) : ''}
                required
                pattern="[0-9]+([.,][0-9]{1,2})?"
                placeholder="0,00"
              />
            </label>
            <label>
              Duração (min)
              <input
                name="duration"
                type="number"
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
                    <span>
                      <Scissors size={18} />
                    </span>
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
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const data = useRemote(`professionals:${auth.session?.user.id}:${space.id}:${page}`, async (signal) => {
    const [professionals, services] = await Promise.all([
      requireSupabase()
        .from('professionals')
        .select('id,establishment_id,display_name,bio,active,professional_services(service_id)', { count: 'exact' })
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
      setEditing(null);
      setMessage('Profissional e serviços atualizados.');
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
          <button
            className="primary-button"
            onClick={() => {
              setEditing('new');
              setError('');
            }}
          >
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
      <RemoteState loading={data.loading} error={data.error} retry={data.reload} />
      <div className="professional-grid">
        {data.data?.professionals.map((person) => (
          <article className="professional-card" key={person.id}>
            <div className="inline-heading">
              <span className="professional-avatar">
                <Users size={24} />
              </span>
              <span className={`status-badge ${person.active ? 'approved' : 'cancelled'}`}>
                {person.active ? 'Ativo' : 'Inativo'}
              </span>
            </div>
            <h3>{person.display_name}</h3>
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
              <button
                className="text-button"
                onClick={() => {
                  setEditing(person);
                  setError('');
                }}
              >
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
export function HoursPage({ space, canManage }: { space: Space; canManage: boolean }) {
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
  const selected = professional || professionals.data?.[0]?.id || '';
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
          <h2>Uma agenda que respeita seu tempo</h2>
          <p>Horários recorrentes por profissional. Fuso do espaço: {space.timezone}.</p>
        </div>
        <Clock3 size={24} />
      </div>
      <div className="table-toolbar">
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
                    type="time"
                    required
                    value={day.breakStart}
                    onChange={(event) => setDay({ ...day, breakStart: event.target.value })}
                  />
                </label>
                <label>
                  Retorno do almoço
                  <input
                    type="time"
                    required
                    value={day.breakEnd}
                    onChange={(event) => setDay({ ...day, breakEnd: event.target.value })}
                  />
                </label>
              </>
            )}
            <label>
              Saída
              <input
                type="time"
                required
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
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().rpc('save_space', {
        p_id: space.id,
        p_name: String(form.get('name')),
        p_description: String(form.get('description')),
        p_category: String(form.get('category')),
        p_city: String(form.get('city')),
        p_neighborhood: String(form.get('neighborhood')),
        p_timezone: String(form.get('timezone')),
        p_notice: Number(form.get('notice')),
      });
      if (result.error) throw result.error;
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
      <SpaceImages space={space} canManage={canManage} changed={saved} />
      <RemoteState loading={categories.loading} error={categories.error} retry={categories.reload} />
      <form className="app-form" onSubmit={save}>
        <fieldset disabled={!canManage || busy}>
          <label>
            Nome do espaço
            <input name="name" defaultValue={space.name} required minLength={2} maxLength={150} />
          </label>
          <label>
            Sobre seu negócio
            <textarea name="description" defaultValue={space.description} rows={4} maxLength={2000} />
          </label>
          <CategorySelect categories={categories.data ?? []} value={space.category_id} />
          <div className="form-columns">
            <label>
              Cidade
              <input name="city" defaultValue={space.city} required minLength={2} maxLength={100} />
            </label>
            <label>
              Bairro
              <input name="neighborhood" defaultValue={space.neighborhood} required minLength={2} maxLength={100} />
            </label>
          </div>
          <div className="form-columns">
            <label>
              Fuso horário IANA
              <input name="timezone" list="timezones" defaultValue={space.timezone} required />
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

export function MembersPage({
  spaceId,
  canManage,
  canEdit,
}: {
  spaceId: string;
  canManage: boolean;
  canEdit: boolean;
}) {
  const auth = useAuth();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const [removeEmail, setRemoveEmail] = useState('');
  const members = useRemote(`members:${auth.session?.user.id}:${spaceId}:${canManage}`, async (signal) => {
    if (!canManage) return [];
    const result = await requireSupabase().rpc('space_members', { p_space: spaceId }).abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
  async function manage(email: string, permission: string, remove = false) {
    if (busy) return;
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().rpc('manage_member', {
        p_space: spaceId,
        p_email: email,
        p_permission: permission,
        p_remove: remove,
      });
      if (result.error) throw result.error;
      setMessage(remove ? 'Acesso removido.' : 'Acesso atualizado.');
      setRemoveEmail('');
      members.reload();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  if (!canManage)
    return (
      <div className="surface dashboard-empty">
        <ShieldCheck size={32} />
        <h2>Acessos protegidos</h2>
        <p>Somente proprietários e gestores podem consultar os acessos da equipe.</p>
      </div>
    );
  return (
    <section className="surface table-surface">
      <div className="panel-heading">
        <div>
          <h2>As pessoas certas em cada espaço</h2>
          <p>
            Gestores editam a operação. Consulta acompanha dados sem alterar. Apenas o proprietário concede acessos.
          </p>
        </div>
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
      <RemoteState loading={members.loading} error={members.error} retry={members.reload} />
      <div className="table-scroll">
        <table className="data-table">
          <thead>
            <tr>
              <th>Pessoa</th>
              <th>Permissão</th>
              <th />
            </tr>
          </thead>
          <tbody>
            {members.data?.map((member) => (
              <tr key={member.user_id}>
                <td>
                  <strong>{member.display_name || 'Perfil ainda não preenchido'}</strong>
                  <small>{member.email}</small>
                </td>
                <td>
                  <span className="status-badge approved">
                    {member.permission === 'owner'
                      ? 'Proprietário'
                      : member.permission === 'manager'
                        ? 'Gestor'
                        : 'Consulta'}
                  </span>
                </td>
                <td>
                  {canEdit && member.permission !== 'owner' && (
                    <button className="text-button danger-text" onClick={() => setRemoveEmail(member.email)}>
                      Remover acesso
                    </button>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {removeEmail && (
        <div className="inline-confirm">
          <span>Remover acesso de {removeEmail}?</span>
          <button className="danger-button" disabled={busy} onClick={() => void manage(removeEmail, 'viewer', true)}>
            Remover
          </button>
          <button className="text-button" onClick={() => setRemoveEmail('')}>
            Voltar
          </button>
        </div>
      )}
      {canEdit && (
        <form
          className="editor-form app-form"
          onSubmit={(event) => {
            event.preventDefault();
            const form = new FormData(event.currentTarget);
            void manage(String(form.get('email')), String(form.get('permission')));
          }}
        >
          <h3>Adicionar ou alterar acesso</h3>
          <p className="field-caption">
            A pessoa precisa ter uma conta na Zelupia. Nenhuma mensagem ou convite externo será enviado.
          </p>
          <div className="form-columns">
            <label>
              E-mail da conta
              <input name="email" type="email" required />
            </label>
            <label>
              Permissão
              <select name="permission">
                <option value="manager">Gestor</option>
                <option value="viewer">Consulta</option>
              </select>
            </label>
          </div>
          <button className="primary-button" disabled={busy}>
            {busy ? 'Salvando…' : 'Salvar acesso'}
          </button>
        </form>
      )}
    </section>
  );
}
