import { useState, type FormEvent } from 'react';
import { Banknote } from 'lucide-react';
import { requireSupabase } from '../../lib/supabase';
import { friendlyError } from '../../lib/errors';
import { PAYMENT_METHODS, PAYMENT_METHOD_LABELS, acceptedMethods, type PaymentMethod } from '../../lib/payment-methods';

/** Dono escolhe as formas de pagamento no local que o espaço aceita. */
export function PaymentMethodsPage({
  space,
  canManage,
  saved,
}: {
  space: { id: string; payment_methods: string[] };
  canManage: boolean;
  saved: () => void;
}) {
  const [selected, setSelected] = useState<PaymentMethod[]>(acceptedMethods(space.payment_methods));
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const configured = acceptedMethods(space.payment_methods).length > 0;

  function toggle(method: PaymentMethod, on: boolean) {
    setMessage('');
    setError('');
    setSelected((current) => PAYMENT_METHODS.filter((item) => (item === method ? on : current.includes(item))));
  }

  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    if (!selected.length) {
      setError('Marque pelo menos uma forma de pagamento.');
      return;
    }
    setBusy(true);
    setError('');
    setMessage('');
    try {
      const result = await requireSupabase().rpc('save_payment_methods', { p_space: space.id, p_methods: selected });
      if (result.error) throw result.error;
      setMessage('Formas de pagamento salvas. Os clientes já escolhem entre elas ao agendar.');
      saved();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }

  return (
    <section className="surface">
      <div className="panel-heading">
        <div>
          <h2>
            <Banknote size={19} /> Formas de pagamento
          </h2>
          <p>
            Marque como o seu espaço recebe no atendimento. Ao agendar, o cliente escolhe uma delas e pode trocar
            depois. O app não cobra nada: é só um aviso para você se preparar.
          </p>
        </div>
      </div>
      {!configured && (
        <div className="notice" role="status">
          Ainda não configurado: enquanto isso, os clientes agendam sem escolher a forma de pagamento.
        </div>
      )}
      <form className="app-form" onSubmit={save} noValidate>
        <fieldset className="payment-methods-settings" disabled={!canManage || busy}>
          <legend>Formas aceitas</legend>
          {PAYMENT_METHODS.map((method) => (
            <label key={method} className={`payment-method-option${selected.includes(method) ? ' selected' : ''}`}>
              <input
                type="checkbox"
                checked={selected.includes(method)}
                onChange={(event) => toggle(method, event.target.checked)}
              />
              {PAYMENT_METHOD_LABELS[method]}
            </label>
          ))}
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
          <button className="primary-button" disabled={busy}>
            {busy ? 'Salvando…' : 'Salvar formas de pagamento'}
          </button>
        )}
      </form>
    </section>
  );
}
