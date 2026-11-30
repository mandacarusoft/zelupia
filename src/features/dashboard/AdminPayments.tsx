import { useState } from 'react';
import { Building2, Search, Wallet } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { friendlyError } from '../../lib/errors';
import { useDebounce } from '../../lib/useDebounce';
import { RemoteState } from '../../components/RemoteState';
import { useAuth } from '../auth/auth-context';
import { useReauth } from '../auth/reauth-context';
import { shortDate } from '../../lib/billing';
import { Pager } from './PlatformPages';

type Row = {
  id: string;
  name: string;
  city: string;
  owner_name: string | null;
  owner_email: string | null;
  allowed: boolean;
  configured: boolean;
  enabled: boolean;
  allowed_at: string | null;
  total_count: number;
};

/**
 * Administração: libera, espaço por espaço, a cobrança dos clientes pelo PIX.
 * Desligado, o dono não vê a área de cobrança e os clientes agendam sem pagamento.
 */
export function AdminPayments() {
  const auth = useAuth();
  const reauth = useReauth();
  const [search, setSearch] = useState('');
  const query = useDebounce(search);
  const [filter, setFilter] = useState('');
  const [page, setPage] = useState(0);
  const [busy, setBusy] = useState('');
  const [message, setMessage] = useState<{ tone: 'success' | 'error'; text: string } | null>(null);
  const list = useRemote(`admin-payments:${auth.session?.user.id}:${query}:${filter}:${page}`, async (signal) => {
    const result = await requireSupabase()
      .rpc('admin_payment_spaces', { p_query: query, p_allowed: filter, p_limit: 20, p_offset: page * 20 })
      .abortSignal(signal);
    if (result.error) throw result.error;
    return { rows: result.data as Row[], total: Number(result.data[0]?.total_count ?? 0) };
  });

  async function toggle(row: Row) {
    if (busy) return;
    const allow = !row.allowed;
    setBusy(row.id);
    setMessage(null);
    try {
      const result = await reauth.run(() =>
        requireSupabase().rpc('admin_set_payments_allowed', { p_space: row.id, p_allowed: allow }),
      );
      if (result.error) throw result.error;
      setMessage({
        tone: 'success',
        text: allow
          ? `PIX habilitado para ${row.name}. O dono já pode configurar a cobrança no painel.`
          : `PIX desabilitado para ${row.name}. Reservas aguardando pagamento viraram confirmadas.`,
      });
      list.reload();
    } catch (cause) {
      setMessage({ tone: 'error', text: friendlyError(cause) });
    } finally {
      setBusy('');
    }
  }

  return (
    <section className="surface table-surface">
      <div className="panel-heading">
        <div>
          <h2>
            <Wallet size={19} /> Pagamentos dos clientes
          </h2>
          <p>
            Escolha quais espaços podem cobrar dos clientes pelo PIX ao agendar. Desabilitado, o espaço não vê a área de
            cobrança e os clientes agendam sem pagamento.
          </p>
        </div>
      </div>
      <div className="table-toolbar">
        <label className="search-field">
          <Search size={17} />
          <input
            placeholder="Buscar espaço ou responsável"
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
          aria-label="Filtrar por liberação"
          value={filter}
          onChange={(event) => {
            setFilter(event.target.value);
            setPage(0);
          }}
        >
          <option value="">Todos os espaços</option>
          <option value="yes">PIX habilitado</option>
          <option value="no">PIX desabilitado</option>
        </select>
      </div>
      {message && (
        <div className={`notice ${message.tone}`} role={message.tone === 'error' ? 'alert' : 'status'}>
          {message.text}
        </div>
      )}
      <RemoteState loading={list.loading} error={list.error} retry={list.reload} />
      {list.data && (
        <>
          <div className="table-scroll">
            <table className="data-table">
              <thead>
                <tr>
                  <th>Espaço</th>
                  <th>Configuração do dono</th>
                  <th>PIX dos clientes</th>
                </tr>
              </thead>
              <tbody>
                {list.data.rows.map((row) => (
                  <tr key={row.id}>
                    <td>
                      <div className="table-identity">
                        <span>
                          <Building2 size={18} />
                        </span>
                        <div>
                          <strong>{row.name}</strong>
                          <small>{row.owner_email ? `${row.owner_name ?? ''} · ${row.owner_email}` : row.city}</small>
                        </div>
                      </div>
                    </td>
                    <td>
                      {!row.configured
                        ? 'Chave PIX não cadastrada'
                        : row.enabled
                          ? 'Cobrança ligada'
                          : 'Cobrança desligada'}
                      {row.allowed && row.allowed_at && <small>habilitado em {shortDate(row.allowed_at)}</small>}
                    </td>
                    <td>
                      <label className={`payment-toggle${row.allowed ? ' on' : ''}`}>
                        <input
                          type="checkbox"
                          checked={row.allowed}
                          disabled={busy === row.id}
                          onChange={() => void toggle(row)}
                        />
                        <span className="payment-toggle-text">
                          <strong>Habilitar PIX</strong>
                          <small>{row.allowed ? 'HABILITADO' : 'DESABILITADO'}</small>
                        </span>
                      </label>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          {!list.data.rows.length && <div className="dashboard-empty">Nenhum espaço encontrado com esses filtros.</div>}
          <Pager page={page} total={list.data.total} onChange={setPage} />
        </>
      )}
    </section>
  );
}
