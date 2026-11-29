import { useState, type FormEvent } from 'react';
import { Wallet } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { friendlyError } from '../../lib/errors';
import { RemoteState } from '../../components/RemoteState';
import { useAuth } from '../auth/auth-context';
import { PixPayment } from '../billing/PixPayment';
import { PIX_KEY_LABELS, normalizePixKey, pixKeyError, type PixKeyType } from '../../lib/pix';
import { formatPhone } from '../../lib/masks';
import { brl } from '../../lib/billing';
import { dueCents, isSplit, type SpacePaymentSettings } from '../../lib/payments';
import { useReauth } from '../auth/reauth-context';

const EXAMPLE_PRICE = 10000;

/** Cobrança do espaço: PIX próprio do empreendedor e percentual pago ao agendar. */
export function PaymentSettingsPage({ spaceId, canManage }: { spaceId: string; canManage: boolean }) {
  const auth = useAuth();
  const settings = useRemote(`space-payment:${auth.session?.user.id}:${spaceId}`, async (signal) => {
    const result = await requireSupabase().rpc('space_payment_settings', { p_space: spaceId }).abortSignal(signal);
    if (result.error) throw result.error;
    return result.data as unknown as SpacePaymentSettings;
  });
  if (!settings.data) return <RemoteState loading={settings.loading} error={settings.error} retry={settings.reload} />;
  return (
    <PaymentForm
      key={JSON.stringify(settings.data)}
      spaceId={spaceId}
      canManage={canManage}
      settings={settings.data}
      saved={settings.reload}
    />
  );
}

function PaymentForm({
  spaceId,
  canManage,
  settings,
  saved,
}: {
  spaceId: string;
  canManage: boolean;
  settings: SpacePaymentSettings;
  saved: () => void;
}) {
  // Primeira configuração já vem ligada: quem preenche o PIX quer cobrar por ele.
  const [enabled, setEnabled] = useState(settings.enabled || !settings.pix_key);
  const [keyType, setKeyType] = useState<PixKeyType>(settings.pix_key_type || 'phone');
  const [preview, setPreview] = useState({
    key: settings.pix_key,
    holder: settings.pix_holder,
    city: settings.pix_city,
    percent: settings.deposit_percent,
  });
  const reauth = useReauth();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    const rawKey = String(form.get('pix_key') ?? '');
    const keyError = pixKeyError(keyType, rawKey);
    if (keyError) return setError(keyError);
    setBusy(true);
    setError('');
    setMessage('');
    try {
      const result = await reauth.run(() =>
        requireSupabase().rpc('save_space_payment_settings', {
          p_space: spaceId,
          p_enabled: enabled,
          p_pix_key_type: rawKey.trim() ? keyType : '',
          p_pix_key: rawKey.trim() ? normalizePixKey(keyType, rawKey) : '',
          p_pix_holder: String(form.get('pix_holder') ?? ''),
          p_pix_city: String(form.get('pix_city') ?? ''),
          p_deposit_percent: Number(form.get('deposit_percent')),
          p_whatsapp: String(form.get('whatsapp') ?? ''),
          p_instructions: String(form.get('instructions') ?? ''),
        }),
      );
      if (result.error) throw result.error;
      setMessage(
        enabled
          ? 'Cobrança pelo PIX LIGADA. Os próximos agendamentos já mostram o QR Code ao cliente.'
          : 'Salvo, mas a cobrança está DESLIGADA: os clientes não veem o PIX. Marque "Cobrar pelo PIX ao agendar" e salve para ligar.',
      );
      saved();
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
    email: 'pix@seuespaco.com',
    phone: '(88) 99999-8888',
    random: '123e4567-e89b-12d3-a456-426614174000',
  };
  const percent = Number.isFinite(preview.percent) ? preview.percent : 50;
  return (
    <section className="surface">
      <div className="panel-heading">
        <div>
          <h2>
            <Wallet size={19} /> Cobrança pelo PIX
          </h2>
          <p>
            O cliente vê o QR Code do <strong>seu</strong> PIX ao agendar. O horário fica reservado como "Aguardando
            pagamento" até você conferir e marcar como pago na Agenda.
          </p>
        </div>
      </div>
      <form
        className="app-form"
        onSubmit={save}
        onInput={(event) => {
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
            percent: Number(value('deposit_percent')),
          });
        }}
      >
        <fieldset disabled={!canManage || busy}>
          <label className={`payment-toggle${enabled ? ' on' : ''}`}>
            <input type="checkbox" checked={enabled} onChange={(event) => setEnabled(event.target.checked)} />
            <span className="payment-toggle-text">
              <strong>Cobrar pelo PIX ao agendar</strong>
              <small>
                {enabled
                  ? 'LIGADO: o cliente vê o QR Code ao reservar.'
                  : 'DESLIGADO: os clientes agendam sem ver o PIX.'}
              </small>
            </span>
          </label>
          <div className="form-columns">
            <label>
              Percentual pago ao agendar (%)
              <input
                name="deposit_percent"
                type="number"
                inputMode="numeric"
                min={0}
                max={100}
                step={1}
                required
                defaultValue={settings.deposit_percent}
              />
              <small>
                50 = metade agora e o resto depois do serviço. 0 = sem divisão: o PIX cobra 100% ao agendar.
              </small>
            </label>
            <label>
              Seu WhatsApp para receber comprovantes
              <input
                name="whatsapp"
                type="tel"
                inputMode="numeric"
                data-mask="phone"
                data-validate="phone"
                required={enabled}
                defaultValue={formatPhone(settings.whatsapp)}
                placeholder="(88) 99999-8888"
              />
            </label>
          </div>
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
                name="pix_key"
                maxLength={77}
                required={enabled}
                data-validate="pix"
                data-pix-type={keyType}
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
                required={enabled}
                pattern="[A-Za-zÀ-ÿ0-9 .&-]+"
                data-pattern-message="Use apenas letras, números e espaços."
                data-required-with="pix_key"
                defaultValue={settings.pix_holder}
              />
            </label>
            <label>
              Cidade do favorecido <small>(até 15 letras)</small>
              <input
                name="pix_city"
                minLength={2}
                maxLength={15}
                required={enabled}
                pattern="[A-Za-zÀ-ÿ ]+"
                data-pattern-message="Use apenas letras e espaços."
                data-required-with="pix_key"
                defaultValue={settings.pix_city}
              />
            </label>
          </div>
          <label>
            Recado para o cliente <small>(opcional)</small>
            <textarea
              name="instructions"
              rows={2}
              maxLength={500}
              defaultValue={settings.instructions}
              placeholder="Ex.: Após pagar, toque em Enviar comprovante. Confirmamos em poucos minutos."
            />
          </label>
        </fieldset>
        {preview.key && (
          <div className="billing-preview">
            <span className="eyebrow">COMO O CLIENTE VÊ · SERVIÇO DE {brl(EXAMPLE_PRICE)}</span>
            <p className="field-caption">
              {isSplit(percent)
                ? `Sinal de ${percent}%: ${brl(dueCents(EXAMPLE_PRICE, percent))} ao agendar e ${brl(EXAMPLE_PRICE - dueCents(EXAMPLE_PRICE, percent))} depois do serviço.`
                : `Valor total de ${brl(EXAMPLE_PRICE)} ao agendar.`}
            </p>
            <PixPayment
              keyType={keyType}
              pixKey={preview.key}
              holder={preview.holder}
              city={preview.city}
              amountCents={dueCents(EXAMPLE_PRICE, percent)}
              txid="PREVIA"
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
        {canManage && (
          <button className="primary-button" disabled={busy}>
            {busy ? 'Salvando…' : 'Salvar cobrança'}
          </button>
        )}
      </form>
    </section>
  );
}
