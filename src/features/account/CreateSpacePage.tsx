import { useState, type FormEvent } from 'react';
import { useNavigate } from 'react-router-dom';
import { Building2, Gift } from 'lucide-react';
import { useAuth } from '../auth/auth-context';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { friendlyError } from '../../lib/errors';
import { RemoteState } from '../../components/RemoteState';
import { LEGAL_VERSION } from '../../lib/legal';
import { MarketingConsent, TermsConsent } from '../legal/ConsentFields';
import { useTrialOffer } from '../billing/useSpaceBilling';
import { AddressFields } from '../../components/AddressFields';
import { readAddress } from '../../lib/address';
import { brl } from '../../lib/billing';

export function CreateSpacePage() {
  const auth = useAuth();
  const navigate = useNavigate();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const trial = useTrialOffer();
  const categories = useRemote('create-space:categories', async (signal) => {
    const result = await requireSupabase()
      .from('categories')
      .select('id,name')
      .eq('active', true)
      .order('display_order')
      .abortSignal(signal);
    if (result.error) throw result.error;
    return result.data;
  });
  async function create(event: FormEvent<HTMLFormElement>) {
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
      const result = await requireSupabase().rpc('create_space', {
        p_name: String(form.get('name')),
        p_category: String(form.get('category')),
        p_city: address.city,
        p_neighborhood: address.neighborhood,
        // O banco recusa o cadastro se a versão aceita não for a vigente.
        p_terms_version: LEGAL_VERSION,
        p_marketing: form.get('marketing') === 'on',
      });
      if (result.error) throw result.error;
      const saved = await requireSupabase().rpc('save_space_address', {
        p_space: result.data,
        p_postal_code: address.postal_code,
        p_state: address.state_code,
        p_city: address.city,
        p_ibge: address.ibge_code,
        p_neighborhood: address.neighborhood,
        p_street: address.street,
        p_number: address.street_number,
      });
      // O espaço já foi criado: se o endereço falhar, ele pode ser corrigido em "Meu espaço".
      if (saved.error) console.warn('[Zelupia] Endereço não salvo no cadastro', saved.error);
      auth.refreshAccess();
      navigate(`/painel/configuracoes?espaco=${result.data}`);
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  return (
    <section className="onboarding-page surface">
      <span className="future-icon">
        <Building2 size={32} />
      </span>
      <span className="eyebrow">SEU NEGÓCIO, MAIS PERTO DE QUEM PRECISA</span>
      <h1>Seu espaço na Zelupia.</h1>
      <p>
        Cadastre o negócio, organize seus serviços e profissionais. A equipe Zelupia revisará o cadastro antes da
        publicação no catálogo.
      </p>
      {trial.data && (
        <div className="trial-offer">
          <Gift size={22} aria-hidden="true" />
          <div>
            <strong>Teste grátis por {trial.data.trial_days} dias, sem compromisso.</strong>
            <span>
              Use tudo: agenda, serviços, profissionais e página no catálogo. Depois, se quiser continuar,{' '}
              {brl(trial.data.price_cents)} a cada{' '}
              {trial.data.period_days === 30 ? 'mês' : `${trial.data.period_days} dias`}, pago por PIX. Nenhum dado de
              cartão é pedido.
            </span>
          </div>
        </div>
      )}
      <RemoteState loading={categories.loading} error={categories.error} retry={categories.reload} />
      {categories.data && (
        <form className="app-form" onSubmit={create}>
          <label>
            Nome do espaço
            <input
              name="name"
              required
              minLength={2}
              maxLength={150}
              pattern=".*[A-Za-zÀ-ÿ].*"
              data-pattern-message="O nome precisa ter letras."
              placeholder="Como seu negócio é conhecido?"
            />
          </label>
          <label>
            Categoria principal
            <select name="category" required>
              {categories.data.map((category) => (
                <option value={category.id} key={category.id}>
                  {category.name}
                </option>
              ))}
            </select>
          </label>
          <AddressFields />
          <div className="consent-box">
            <strong>Finalize seu cadastro</strong>
            <small className="field-caption">Antes de concluir, leia e confirme as condições abaixo.</small>
            <TermsConsent forBusiness />
            <MarketingConsent />
          </div>
          {error && (
            <div className="notice error" role="alert">
              {error}
            </div>
          )}
          <button className="primary-button" disabled={busy}>
            {busy ? 'Criando seu espaço…' : 'Criar espaço e configurar'}
          </button>
        </form>
      )}
    </section>
  );
}
