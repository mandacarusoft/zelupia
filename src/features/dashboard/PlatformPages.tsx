import { useState, type FormEvent } from 'react';
import { Link } from 'react-router-dom';
import { Activity, Building2, Download, Pencil, Plus, Search, X } from 'lucide-react';
import type { Database } from '../../types/database';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { useAuth } from '../auth/auth-context';
import { friendlyError } from '../../lib/errors';
import { displayDate } from '../../lib/dates';
import { RemoteState } from '../../components/RemoteState';
import { useDebounce } from '../../lib/useDebounce';

export function Pager({ page, total, onChange }: { page: number; total: number; onChange: (page: number) => void }) {
  return (
    <div className="table-pagination">
      <span>
        {total} {total === 1 ? 'registro' : 'registros'} · página {page + 1} de {Math.max(1, Math.ceil(total / 20))}
      </span>
      <div>
        <button className="secondary-button" disabled={page === 0} onClick={() => onChange(page - 1)}>
          Anterior
        </button>
        <button className="secondary-button" disabled={(page + 1) * 20 >= total} onClick={() => onChange(page + 1)}>
          Próxima
        </button>
      </div>
    </div>
  );
}
function downloadCsv(rows: string[][], file: string) {
  const safe = (value: string) => `"${(/^[=+\-@\t\r]/.test(value) ? `'${value}` : value).replaceAll('"', '""')}"`;
  const url = URL.createObjectURL(
    new Blob(['\uFEFF', rows.map((row) => row.map(safe).join(';')).join('\r\n')], { type: 'text/csv;charset=utf-8' }),
  );
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = file;
  anchor.click();
  URL.revokeObjectURL(url);
}
export function AdminSpaces() {
  const auth = useAuth();
  const [search, setSearch] = useState('');
  const query = useDebounce(search);
  const [status, setStatus] = useState('');
  const [page, setPage] = useState(0);
  const [busy, setBusy] = useState('');
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const [action, setAction] = useState<{ id: string; name: string; status: string } | null>(null);
  const spaces = useRemote(`admin-spaces:${auth.session?.user.id}:${query}:${status}:${page}`, async (signal) => {
    let request = requireSupabase()
      .from('establishments')
      .select('id,slug,name,category_id,city,neighborhood,review_status,published,is_demo,created_at', {
        count: 'exact',
      })
      .order('created_at', { ascending: false })
      .order('id')
      .range(page * 20, page * 20 + 19);
    if (query) request = request.ilike('name', `%${query}%`);
    if (status) request = request.eq('review_status', status);
    const result = await request.abortSignal(signal);
    if (result.error) throw result.error;
    return { rows: result.data, total: result.count ?? 0 };
  });
  async function review() {
    if (!action || busy) return;
    setBusy(action.id);
    setError('');
    setMessage('');
    try {
      const result = await requireSupabase().rpc('review_space', { p_id: action.id, p_status: action.status });
      if (result.error) throw result.error;
      setMessage('Situação do espaço atualizada.');
      setAction(null);
      spaces.reload();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy('');
    }
  }
  return (
    <section className="surface table-surface">
      <div className="panel-heading">
        <div>
          <h2>Espaços que fazem parte</h2>
          <p>Revise cadastros, acompanhe publicações e entre na gestão de cada negócio.</p>
        </div>
        <Link className="secondary-button" to="/cadastrar-espaco">
          <Plus size={16} /> Cadastrar espaço
        </Link>
      </div>
      <div className="table-toolbar">
        <label className="search-field">
          <Search size={17} />
          <input
            placeholder="Buscar nome do espaço"
            aria-label="Buscar espaços"
            value={search}
            maxLength={120}
            onChange={(event) => {
              setSearch(event.target.value);
              setPage(0);
            }}
          />
        </label>
        <select
          aria-label="Filtrar espaços por situação"
          value={status}
          onChange={(event) => {
            setStatus(event.target.value);
            setPage(0);
          }}
        >
          <option value="">Todas as situações</option>
          <option value="pending">Pendentes</option>
          <option value="approved">Aprovados</option>
          <option value="suspended">Suspensos</option>
        </select>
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
      {action && (
        <div className="inline-confirm">
          <span>
            {action.status === 'approved'
              ? 'Publicar'
              : action.status === 'suspended'
                ? 'Suspender publicação de'
                : 'Voltar à revisão de'}{' '}
            <strong>{action.name}</strong>? Agendamentos existentes serão preservados.
          </span>
          <button className="primary-button" disabled={Boolean(busy)} onClick={review}>
            {busy ? 'Salvando…' : 'Confirmar'}
          </button>
          <button className="text-button" onClick={() => setAction(null)}>
            Voltar
          </button>
        </div>
      )}
      <RemoteState loading={spaces.loading} error={spaces.error} retry={spaces.reload} />
      {spaces.data && (
        <>
          <div className="table-scroll">
            <table className="data-table">
              <thead>
                <tr>
                  <th>Espaço</th>
                  <th>Localização</th>
                  <th>Situação</th>
                  <th>Cadastro</th>
                  <th>Ações</th>
                </tr>
              </thead>
              <tbody>
                {spaces.data.rows.map((space) => (
                  <tr key={space.id}>
                    <td>
                      <div className="table-identity">
                        <span>
                          <Building2 size={18} />
                        </span>
                        <div>
                          <strong>{space.name}</strong>
                          <small>
                            {space.is_demo ? 'Exemplo · ' : ''}
                            {space.category_id}
                          </small>
                        </div>
                      </div>
                    </td>
                    <td>
                      {space.city}
                      <small>{space.neighborhood}</small>
                    </td>
                    <td>
                      <span className={`status-badge ${space.review_status}`}>
                        {space.review_status === 'approved'
                          ? 'Aprovado'
                          : space.review_status === 'pending'
                            ? 'Pendente'
                            : 'Suspenso'}
                      </span>
                    </td>
                    <td>{displayDate(space.created_at).split(',')[0]}</td>
                    <td>
                      <div className="row-actions">
                        <Link className="text-button" to={`/painel?espaco=${space.id}`}>
                          Gerenciar
                        </Link>
                        {space.review_status !== 'approved' && (
                          <button
                            className="text-button"
                            onClick={() => setAction({ id: space.id, name: space.name, status: 'approved' })}
                          >
                            Aprovar
                          </button>
                        )}
                        {space.review_status === 'approved' && (
                          <button
                            className="text-button danger-text"
                            onClick={() => setAction({ id: space.id, name: space.name, status: 'suspended' })}
                          >
                            Suspender
                          </button>
                        )}
                        {space.published && (
                          <Link className="text-button" to={`/espacos/${space.slug}`}>
                            Ver página
                          </Link>
                        )}
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          {!spaces.data.rows.length && (
            <div className="dashboard-empty">Nenhum espaço encontrado com esses filtros.</div>
          )}
          <Pager page={page} total={spaces.data.total} onChange={setPage} />
        </>
      )}
    </section>
  );
}
export function AdminCustomers() {
  const auth = useAuth();
  const [search, setSearch] = useState('');
  const query = useDebounce(search);
  const [page, setPage] = useState(0);
  const customers = useRemote(`customers:${auth.session?.user.id}:${query}:${page}`, async (signal) => {
    const result = await requireSupabase()
      .rpc('admin_customers', { p_query: query, p_offset: page * 20, p_limit: 20 })
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
  return (
    <section className="surface table-surface">
      <div className="panel-heading">
        <div>
          <h2>Quem confia no nosso cuidado</h2>
          <p>Clientes cadastrados. Dados pessoais disponíveis apenas à administração autorizada.</p>
        </div>
        <button
          className="secondary-button"
          disabled={!customers.data?.length}
          onClick={() =>
            downloadCsv(
              [
                ['Nome', 'Email', 'Telefone', 'Agendamentos'],
                ...customers.data!.map((row) => [
                  row.display_name,
                  row.email,
                  row.phone ?? '',
                  String(row.appointments),
                ]),
              ],
              'zelupia-clientes-pagina.csv',
            )
          }
        >
          <Download size={15} /> Exportar página
        </button>
      </div>
      <div className="table-toolbar">
        <label className="search-field">
          <Search size={17} />
          <input
            aria-label="Buscar clientes"
            placeholder="Buscar nome ou e-mail"
            value={search}
            maxLength={120}
            onChange={(event) => {
              setSearch(event.target.value);
              setPage(0);
            }}
          />
        </label>
      </div>
      <RemoteState loading={customers.loading} error={customers.error} retry={customers.reload} />
      {customers.data && (
        <>
          <div className="table-scroll">
            <table className="data-table">
              <thead>
                <tr>
                  <th>Cliente</th>
                  <th>Contato</th>
                  <th>Agendamentos</th>
                  <th>Cadastro</th>
                </tr>
              </thead>
              <tbody>
                {customers.data.map((customer) => (
                  <tr key={customer.id}>
                    <td>
                      <strong>{customer.display_name}</strong>
                      <small>{customer.email}</small>
                    </td>
                    <td>{customer.phone || 'Não informado'}</td>
                    <td>{customer.appointments}</td>
                    <td>{displayDate(customer.created_at).split(',')[0]}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          {!customers.data.length && <div className="dashboard-empty">Nenhum cliente encontrado.</div>}
          <Pager page={page} total={Number(customers.data[0]?.total_count ?? 0)} onChange={setPage} />
        </>
      )}
    </section>
  );
}
const actionLabels: Record<string, string> = {
  'space.created': 'Espaço cadastrado',
  'space.updated': 'Perfil do espaço atualizado',
  'space.approved': 'Espaço aprovado',
  'space.suspended': 'Publicação suspensa',
  'service.saved': 'Serviço salvo',
  'professional.saved': 'Profissional salvo',
  'hours.updated': 'Horários atualizados',
  'calendar.blocked': 'Período bloqueado',
  'appointment.booked': 'Agendamento criado',
  'appointment.cancelled': 'Agendamento cancelado',
  'appointment.completed': 'Atendimento concluído',
  'appointment.rescheduled': 'Agendamento remarcado',
  'member.updated': 'Acesso da equipe atualizado',
  'category.saved': 'Categoria atualizada',
};
export function AuditPage() {
  const auth = useAuth();
  const [page, setPage] = useState(0);
  const events = useRemote(`audit:${auth.session?.user.id}:${page}`, async (signal) => {
    const result = await requireSupabase()
      .rpc('audit_events', { p_offset: page * 20, p_limit: 20 })
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
  return (
    <section className="surface table-surface">
      <div className="panel-heading">
        <div>
          <h2>O que acontece na Zelupia</h2>
          <p>Histórico de ações operacionais, sem senhas, tokens ou conteúdo privado dos formulários.</p>
        </div>
        <button className="secondary-button" onClick={events.reload}>
          Atualizar
        </button>
      </div>
      <RemoteState loading={events.loading} error={events.error} retry={events.reload} />
      <div className="activity-list">
        {events.data?.map((event) => (
          <article key={event.id}>
            <span className="activity-icon">
              <Activity size={17} />
            </span>
            <div>
              <strong>{actionLabels[event.action] ?? event.action}</strong>
              <p>
                {event.actor_name}
                {event.space_name ? ` · ${event.space_name}` : ''}
              </p>
            </div>
            <time>{displayDate(event.created_at)}</time>
          </article>
        ))}
      </div>
      {events.data && !events.data.length && (
        <div className="dashboard-empty">As próximas ações administrativas aparecerão aqui.</div>
      )}
      {events.data && <Pager page={page} total={Number(events.data[0]?.total_count ?? 0)} onChange={setPage} />}
    </section>
  );
}
type Category = Database['public']['Tables']['categories']['Row'];
export function CategoriesPage() {
  const auth = useAuth();
  const [editing, setEditing] = useState<Category | 'new' | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const categories = useRemote(`admin-categories:${auth.session?.user.id}`, async (signal) => {
    const result = await requireSupabase()
      .from('categories')
      .select('id,name,description,display_order,active')
      .order('display_order')
      .limit(100)
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().rpc('save_category', {
        p_id: String(form.get('id')).trim(),
        p_name: String(form.get('name')),
        p_description: String(form.get('description')),
        p_order: Number(form.get('order')),
        p_active: form.get('active') === 'on',
      });
      if (result.error) throw result.error;
      setEditing(null);
      setMessage('Categoria salva.');
      categories.reload();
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
          <h2>Um catálogo que pode crescer</h2>
          <p>Adicione novas categorias sem alterar o código da aplicação.</p>
        </div>
        <button
          className="primary-button"
          onClick={() => {
            setEditing('new');
            setError('');
          }}
        >
          <Plus size={16} /> Nova categoria
        </button>
      </div>
      {message && (
        <div className="notice success" role="status">
          {message}
        </div>
      )}
      {editing && (
        <form className="editor-form app-form" onSubmit={save} key={item?.id ?? 'new'}>
          <div className="inline-heading">
            <h3>{item ? 'Editar categoria' : 'Nova categoria'}</h3>
            <button
              className="icon-button"
              type="button"
              aria-label="Fechar formulário"
              onClick={() => setEditing(null)}
            >
              <X size={18} />
            </button>
          </div>
          <div className="form-columns">
            <label>
              Identificador
              <input
                name="id"
                defaultValue={item?.id ?? ''}
                readOnly={Boolean(item)}
                pattern="[a-z0-9-]+"
                data-mask="slug"
                data-pattern-message="Use apenas letras minúsculas sem acento, números e hífen (ex.: massagem)."
                required
                maxLength={80}
                placeholder="ex.: massagem"
              />
            </label>
            <label>
              Nome
              <input name="name" defaultValue={item?.name ?? ''} required maxLength={80} />
            </label>
          </div>
          <label>
            Descrição
            <input name="description" defaultValue={item?.description ?? ''} maxLength={250} />
          </label>
          <label>
            Ordem de exibição
            <input
              name="order"
              type="number"
              inputMode="numeric"
              min={0}
              max={1000}
              defaultValue={item?.display_order ?? 0}
              required
            />
          </label>
          <label className="check-label">
            <input name="active" type="checkbox" defaultChecked={item?.active ?? true} /> Categoria ativa
          </label>
          {error && (
            <div className="notice error" role="alert">
              {error}
            </div>
          )}
          <button className="primary-button" disabled={busy}>
            {busy ? 'Salvando…' : 'Salvar categoria'}
          </button>
        </form>
      )}
      <RemoteState loading={categories.loading} error={categories.error} retry={categories.reload} />
      <div className="table-scroll">
        <table className="data-table">
          <thead>
            <tr>
              <th>Categoria</th>
              <th>Descrição</th>
              <th>Ordem</th>
              <th>Situação</th>
              <th />
            </tr>
          </thead>
          <tbody>
            {categories.data?.map((category) => (
              <tr key={category.id}>
                <td>
                  <strong>{category.name}</strong>
                  <small>{category.id}</small>
                </td>
                <td>{category.description}</td>
                <td>{category.display_order}</td>
                <td>
                  <span className={`status-badge ${category.active ? 'approved' : 'cancelled'}`}>
                    {category.active ? 'Ativa' : 'Inativa'}
                  </span>
                </td>
                <td>
                  <button
                    className="text-button"
                    onClick={() => {
                      setEditing(category);
                      setError('');
                    }}
                  >
                    <Pencil size={14} /> Editar
                  </button>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </section>
  );
}
