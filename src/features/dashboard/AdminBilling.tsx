import { useState, type FormEvent } from 'react';
import { Link } from 'react-router-dom';
import { Building2, CreditCard, Gift, PauseCircle, PlayCircle, Search, Settings2, Sparkles } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { friendlyError } from '../../lib/errors';
import { RemoteState } from '../../components/RemoteState';
import { useAuth } from '../auth/auth-context';
import { Pager } from './PlatformPages';
import { useDebounce } from '../../lib/useDebounce';
import {
  BILLING_LABELS,
  billingTone,
  brl,
  daysText,
  shortDate,
  type BillingStatus,
  type PlatformSettings,
} from '../../lib/billing';
import { formatMoney, formatPhone } from '../../lib/masks';
import { PIX_KEY_LABELS, normalizePixKey, pixKeyError, type PixKeyType } from '../../lib/pix';
import { PixPayment } from '../billing/PixPayment';
import { useReauth } from '../auth/reauth-context';

type Action = 'register_payment' | 'extend_trial' | 'suspend' | 'reactivate' | 'courtesy';
const ACTION_LABELS: Record<Action, string> = {
  register_payment: 'Registrar pagamento',
  extend_trial: 'Estender teste grátis',
  suspend: 'Suspender',
  reactivate: 'Reativar',
  courtesy: 'Liberar sem vencimento',
};

/** Página da administração: regras do teste grátis, PIX e situação de cada espaço. */
export function AdminBilling() {
  return (
    <div className="admin-billing">
      <BillingSettings />
      <BillingList />
    </div>
  );
}

function BillingSettings() {
  const auth = useAuth();
  const settings = useRemote(`platform-settings:${auth.session?.user.id}`, async (signal) => {
    const result = await requireSupabase().rpc('admin_platform_settings').abortSignal(signal);
    if (result.error) throw result.error;
    return result.data as unknown as PlatformSettings;
  });
  const [open, setOpen] = useState(false);
  if (!settings.data) return <RemoteState loading={settings.loading} error={settings.error} retry={settings.reload} />;
  const s = settings.data;
  return (
    <section className="surface">
      <div className="panel-heading">
        <div>
          <h2>
            <Settings2 size={19} /> Teste grátis, plano e PIX
          </h2>
          <p>
            Novos espaços ganham <strong>{s.trial_days} dias</strong> grátis. Depois, {brl(s.price_cents)} a cada{' '}
            {s.period_days} dias por PIX
            {s.pix_key ? (
              <>
                {' '}
                · chave {PIX_KEY_LABELS[s.pix_key_type as Exclude<PixKeyType, ''>]}: <strong>{s.pix_key}</strong>
              </>
            ) : (
              <strong className="danger-text"> · chave PIX ainda não cadastrada</strong>
            )}
            .
          </p>
        </div>
        <button className="secondary-button" onClick={() => setOpen(!open)}>
          {open ? 'Fechar' : 'Editar'}
        </button>
      </div>
      {open && (
        <SettingsForm
          settings={s}
          onSaved={() => {
            settings.reload();
            setOpen(false);
          }}
        />
      )}
    </section>
  );
}

function SettingsForm({ settings, onSaved }: { settings: PlatformSettings; onSaved: () => void }) {
  const [keyType, setKeyType] = useState<PixKeyType>(settings.pix_key_type || 'email');
  const [preview, setPreview] = useState({
    key: settings.pix_key,
    holder: settings.pix_holder,
    city: settings.pix_city,
    price: settings.price_cents,
  });
  const reauth = useReauth();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    const rawKey = String(form.get('pix_key') ?? '');
    const keyError = pixKeyError(keyType, rawKey);
    if (keyError) {
      setError(keyError);
      return;
    }
    const price = Math.round(Number(String(form.get('price')).replace(',', '.')) * 100);
    setBusy(true);
    setError('');
    try {
      const result = await reauth.run(() =>
        requireSupabase().rpc('admin_save_platform_settings', {
          p_trial_days: Number(form.get('trial_days')),
          p_grace_days: Number(form.get('grace_days')),
          p_plan_name: String(form.get('plan_name')),
          p_price_cents: price,
          p_period_days: Number(form.get('period_days')),
          p_pix_key_type: rawKey.trim() ? keyType : '',
          p_pix_key: rawKey.trim() ? normalizePixKey(keyType, rawKey) : '',
          p_pix_holder: String(form.get('pix_holder')),
          p_pix_city: String(form.get('pix_city')),
          p_instructions: String(form.get('instructions')),
          p_support: String(form.get('support')),
        }),
      );
      if (result.error) throw result.error;
      onSaved();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  const keyPlaceholder: Record<PixKeyType, string> = {
    '': '',
    cpf: '000.000.000-00',
    cnpj: '00.000.000/0000-00',
    email: 'pix@suaempresa.com',
    phone: '(88) 99999-8888',
    random: '123e4567-e89b-12d3-a456-426614174000',
  };
  return (
    <form
      className="editor-form app-form billing-settings-form"
      onSubmit={save}
      onInput={(event) => {
        // O seletor de tipo é controlado pelo React: atualizar a prévia no evento "input"
        // dele re-renderizava antes do "change" e desfazia a escolha.
        if (event.target instanceof HTMLSelectElement) return;
        const form = event.currentTarget;
        const value = (name: string) => (form.elements.namedItem(name) as HTMLInputElement | null)?.value ?? '';
        setPreview({
          key:
            value('pix_key') && !pixKeyError(keyType, value('pix_key'))
              ? normalizePixKey(keyType, value('pix_key'))
              : '',
          holder: value('pix_holder'),
          city: value('pix_city'),
          price: Math.round(Number(value('price').replace(',', '.')) * 100) || 0,
        });
      }}
    >
      <h3>Teste grátis e plano</h3>
      <div className="form-columns three">
        <label>
          Dias de teste grátis
          <input
            name="trial_days"
            type="number"
            inputMode="numeric"
            min={1}
            max={90}
            required
            defaultValue={settings.trial_days}
          />
        </label>
        <label>
          Tolerância após vencer (dias)
          <input
            name="grace_days"
            type="number"
            inputMode="numeric"
            min={0}
            max={30}
            required
            defaultValue={settings.grace_days}
          />
        </label>
        <label>
          Cobrança a cada (dias)
          <input
            name="period_days"
            type="number"
            inputMode="numeric"
            min={1}
            max={366}
            required
            defaultValue={settings.period_days}
          />
        </label>
      </div>
      <div className="form-columns">
        <label>
          Nome do plano
          <input name="plan_name" required minLength={2} maxLength={80} defaultValue={settings.plan_name} />
        </label>
        <label>
          Valor (R$)
          <input
            name="price"
            inputMode="decimal"
            data-mask="money"
            required
            pattern="[0-9]+([.,][0-9]{1,2})?"
            data-pattern-message="Use um valor como 49,90."
            defaultValue={formatMoney(String(settings.price_cents / 100))}
          />
        </label>
      </div>

      <h3>Recebimento por PIX</h3>
      <p className="field-caption">
        Esses dados aparecem para o empreendedor quando o teste estiver acabando, quando a assinatura vencer ou quando o
        espaço for suspenso.
      </p>
      <div className="form-columns">
        <label>
          Tipo da chave
          <select
            name="pix_key_type"
            required
            value={keyType}
            onChange={(event) => setKeyType(event.target.value as PixKeyType)}
          >
            {(Object.keys(PIX_KEY_LABELS) as Exclude<PixKeyType, ''>[]).map((type) => (
              <option key={type} value={type}>
                {PIX_KEY_LABELS[type]}
              </option>
            ))}
          </select>
        </label>
        <label>
          Chave PIX
          <input
            key={keyType}
            data-validate="pix"
            data-pix-type={keyType}
            name="pix_key"
            maxLength={77}
            placeholder={keyPlaceholder[keyType]}
            inputMode={
              keyType === 'cpf' || keyType === 'cnpj' || keyType === 'phone'
                ? 'numeric'
                : keyType === 'email'
                  ? 'email'
                  : 'text'
            }
            data-mask={keyType === 'phone' ? 'phone' : keyType === 'email' ? 'email' : undefined}
            defaultValue={
              settings.pix_key_type === keyType
                ? keyType === 'phone'
                  ? formatPhone(settings.pix_key)
                  : settings.pix_key
                : ''
            }
          />
        </label>
      </div>
      <div className="form-columns">
        <label>
          Nome do favorecido <small>(até 25 letras, como no banco)</small>
          <input
            name="pix_holder"
            minLength={2}
            maxLength={25}
            pattern="[A-Za-zÀ-ÿ0-9 .&-]+"
            data-pattern-message="Use apenas letras, números e espaços."
            data-required-with="pix_key"
            defaultValue={settings.pix_holder}
            placeholder="Zelupia"
          />
        </label>
        <label>
          Cidade do favorecido <small>(até 15 letras)</small>
          <input
            name="pix_city"
            minLength={2}
            maxLength={15}
            pattern="[A-Za-zÀ-ÿ ]+"
            data-pattern-message="Use apenas letras e espaços."
            data-required-with="pix_key"
            defaultValue={settings.pix_city}
            placeholder="Ipaumirim"
          />
        </label>
      </div>
      <label>
        Instruções de pagamento <small>(opcional)</small>
        <textarea
          name="instructions"
          rows={3}
          maxLength={1000}
          defaultValue={settings.payment_instructions}
          placeholder="Ex.: Após pagar, envie o comprovante pelo WhatsApp. A liberação acontece em até 1 dia útil."
        />
      </label>
      <label>
        Contato para dúvidas e comprovantes <small>(opcional)</small>
        <input
          name="support"
          minLength={8}
          maxLength={120}
          defaultValue={settings.support_contact}
          placeholder="WhatsApp (88) 99999-8888 ou financeiro@zelupia.com"
        />
      </label>
      {preview.key && (
        <div className="billing-preview">
          <span className="eyebrow">COMO O EMPREENDEDOR VÊ</span>
          <PixPayment
            keyType={keyType}
            pixKey={preview.key}
            holder={preview.holder}
            city={preview.city}
            amountCents={preview.price}
            txid="ZELPREVIA"
          />
        </div>
      )}
      {error && (
        <div className="notice error" role="alert">
          {error}
        </div>
      )}
      <button className="primary-button" disabled={busy}>
        {busy ? 'Salvando…' : 'Salvar configurações'}
      </button>
    </form>
  );
}

type Row = {
  id: string;
  name: string;
  city: string;
  owner_name: string | null;
  owner_email: string | null;
  status: string;
  ends_at: string | null;
  days_left: number | null;
  blocked: boolean;
  last_payment_at: string | null;
  admin_note: string;
};

function BillingList() {
  const auth = useAuth();
  const [search, setSearch] = useState('');
  const query = useDebounce(search);
  const [status, setStatus] = useState('');
  const [page, setPage] = useState(0);
  const [action, setAction] = useState<{ row: Row; kind: Action } | null>(null);
  const [message, setMessage] = useState('');
  const list = useRemote(`admin-billing:${auth.session?.user.id}:${query}:${status}:${page}`, async (signal) => {
    const result = await requireSupabase()
      .rpc('admin_billing_list', { p_query: query, p_status: status, p_limit: 20, p_offset: page * 20 })
      .abortSignal(signal);
    if (result.error) throw result.error;
    return { rows: result.data as Row[], total: Number(result.data[0]?.total_count ?? 0) };
  });
  return (
    <section className="surface table-surface">
      <div className="panel-heading">
        <div>
          <h2>
            <CreditCard size={19} /> Assinaturas dos espaços
          </h2>
          <p>Acompanhe quem está no teste grátis, quem precisa pagar e libere o acesso depois do PIX.</p>
        </div>
      </div>
      <div className="table-toolbar">
        <label className="search-field">
          <Search size={17} />
          <input
            placeholder="Buscar espaço ou responsável"
            aria-label="Buscar assinaturas"
            value={search}
            maxLength={120}
            onChange={(event) => {
              setSearch(event.target.value);
              setPage(0);
            }}
          />
        </label>
        <select
          aria-label="Filtrar por situação"
          value={status}
          onChange={(event) => {
            setStatus(event.target.value);
            setPage(0);
          }}
        >
          <option value="">Todas as situações</option>
          <option value="attention">Precisam de atenção</option>
          <option value="trial">Em teste grátis</option>
          <option value="active">Assinantes</option>
          <option value="blocked">Bloqueados</option>
          <option value="suspended">Suspensos</option>
        </select>
      </div>
      {message && (
        <div className="notice success" role="status">
          {message}
        </div>
      )}
      {action && (
        <ActionPanel
          key={`${action.row.id}:${action.kind}`}
          row={action.row}
          kind={action.kind}
          onClose={() => setAction(null)}
          onDone={(text) => {
            setAction(null);
            setMessage(text);
            list.reload();
          }}
        />
      )}
      <RemoteState loading={list.loading} error={list.error} retry={list.reload} />
      {list.data && (
        <>
          <div className="table-scroll">
            <table className="data-table">
              <thead>
                <tr>
                  <th>Espaço</th>
                  <th>Situação</th>
                  <th>Vencimento</th>
                  <th>Último pagamento</th>
                  <th>Ações</th>
                </tr>
              </thead>
              <tbody>
                {list.data.rows.map((row) => {
                  const st = row.status as BillingStatus;
                  return (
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
                        <span className={`status-badge ${billingTone(st)}`}>{BILLING_LABELS[st]}</span>
                        {row.admin_note && <small>{row.admin_note}</small>}
                      </td>
                      <td>
                        {row.ends_at ? shortDate(row.ends_at) : 'Sem vencimento'}
                        {row.days_left !== null && (
                          <small>
                            {row.days_left > 0
                              ? `faltam ${daysText(row.days_left)}`
                              : `venceu há ${daysText(-row.days_left || 1)}`}
                          </small>
                        )}
                      </td>
                      <td>{row.last_payment_at ? shortDate(row.last_payment_at) : '—'}</td>
                      <td>
                        <div className="row-actions">
                          <button className="text-button" onClick={() => setAction({ row, kind: 'register_payment' })}>
                            <CreditCard size={15} /> Pagamento
                          </button>
                          <button className="text-button" onClick={() => setAction({ row, kind: 'extend_trial' })}>
                            <Gift size={15} /> + Teste
                          </button>
                          {st === 'suspended' ? (
                            <button className="text-button" onClick={() => setAction({ row, kind: 'reactivate' })}>
                              <PlayCircle size={15} /> Reativar
                            </button>
                          ) : (
                            <button
                              className="text-button danger-text"
                              onClick={() => setAction({ row, kind: 'suspend' })}
                            >
                              <PauseCircle size={15} /> Suspender
                            </button>
                          )}
                          <button className="text-button" onClick={() => setAction({ row, kind: 'courtesy' })}>
                            <Sparkles size={15} /> Cortesia
                          </button>
                          <Link className="text-button" to={`/painel/assinatura?espaco=${row.id}`}>
                            Ver painel
                          </Link>
                        </div>
                      </td>
                    </tr>
                  );
                })}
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

function ActionPanel({
  row,
  kind,
  onClose,
  onDone,
}: {
  row: Row;
  kind: Action;
  onClose: () => void;
  onDone: (message: string) => void;
}) {
  const [mode, setMode] = useState<'period' | 'date'>('period');
  const reauth = useReauth();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    setBusy(true);
    setError('');
    try {
      const result = await reauth.run(() =>
        requireSupabase().rpc('admin_set_billing', {
          p_space: row.id,
          p_action: kind,
          p_days: kind === 'extend_trial' ? Number(form.get('days')) : undefined,
          p_until: kind === 'register_payment' && mode === 'date' ? String(form.get('until')) : undefined,
          p_note: String(form.get('note') ?? ''),
        }),
      );
      if (result.error) throw result.error;
      onDone(`${ACTION_LABELS[kind]}: ${row.name} atualizado.`);
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  const today = new Date().toLocaleDateString('en-CA', { timeZone: 'America/Fortaleza' });
  return (
    <form className="editor-form app-form billing-action" onSubmit={submit}>
      <h3>
        {ACTION_LABELS[kind]} · {row.name}
      </h3>
      {kind === 'register_payment' && (
        <>
          <p className="field-caption">Confirme somente depois de ver o PIX na conta. O espaço é liberado na hora.</p>
          <fieldset className="radio-row">
            <label className="check-label">
              <input type="radio" name="mode" checked={mode === 'period'} onChange={() => setMode('period')} /> Somar um
              período a partir do vencimento atual (ou de hoje)
            </label>
            <label className="check-label">
              <input type="radio" name="mode" checked={mode === 'date'} onChange={() => setMode('date')} /> Definir até
              quando está pago
            </label>
          </fieldset>
          {mode === 'date' && (
            <label>
              Pago até (inclusive)
              <input name="until" type="date" required min={today} />
            </label>
          )}
        </>
      )}
      {kind === 'extend_trial' && (
        <label>
          Quantos dias a mais de teste grátis?
          <input name="days" type="number" inputMode="numeric" min={1} max={90} required defaultValue={7} />
        </label>
      )}
      {kind === 'suspend' && (
        <p className="field-caption">
          O espaço sai do catálogo e o painel fica só para consulta. O responsável verá os dados do PIX para
          regularizar. Agendamentos já marcados continuam valendo.
        </p>
      )}
      {kind === 'reactivate' && (
        <p className="field-caption">
          Remove a suspensão. Se o teste ou o pagamento já tiver vencido, o espaço continua bloqueado até você registrar
          um pagamento ou estender o teste.
        </p>
      )}
      {kind === 'courtesy' && (
        <p className="field-caption">
          O espaço fica ativo sem data de vencimento (parcerias, cortesias, testes internos).
        </p>
      )}
      <label>
        Observação interna <small>(opcional, só a administração vê)</small>
        <input
          name="note"
          maxLength={300}
          placeholder={kind === 'suspend' ? 'Ex.: PIX não identificado' : 'Ex.: PIX recebido em 28/11'}
        />
      </label>
      {error && (
        <div className="notice error" role="alert">
          {error}
        </div>
      )}
      <div className="row-actions">
        <button className={kind === 'suspend' ? 'danger-button' : 'primary-button'} disabled={busy}>
          {busy ? 'Salvando…' : 'Confirmar'}
        </button>
        <button type="button" className="text-button" onClick={onClose}>
          Cancelar
        </button>
      </div>
    </form>
  );
}
