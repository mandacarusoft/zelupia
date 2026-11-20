import { useState, type FormEvent } from 'react';
import { useNavigate } from 'react-router-dom';
import { Building2 } from 'lucide-react';
import { useAuth } from '../auth/auth-context';
import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { friendlyError } from '../../lib/errors';
import { RemoteState } from '../../components/RemoteState';
import { LEGAL_VERSION } from '../../lib/legal';
import { MarketingConsent, TermsConsent } from '../legal/ConsentFields';

export function CreateSpacePage() {
  const auth = useAuth();
  const navigate = useNavigate();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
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
    setBusy(true);
    setError('');
    try {
      const result = await requireSupabase().rpc('create_space', {
        p_name: String(form.get('name')),
        p_category: String(form.get('category')),
        p_city: String(form.get('city')),
        p_neighborhood: String(form.get('neighborhood')),
        // O banco recusa o cadastro se a versão aceita não for a vigente.
        p_terms_version: LEGAL_VERSION,
        p_marketing: form.get('marketing') === 'on',
      });
      if (result.error) throw result.error;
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
      <RemoteState loading={categories.loading} error={categories.error} retry={categories.reload} />
      {categories.data && (
        <form className="app-form" onSubmit={create}>
          <label>
            Nome do espaço
            <input name="name" required minLength={2} maxLength={150} placeholder="Como seu negócio é conhecido?" />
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
          <div className="form-columns">
            <label>
              Cidade
              <input name="city" defaultValue="Ipaumirim" required minLength={2} maxLength={100} />
            </label>
            <label>
              Bairro
              <input name="neighborhood" required minLength={2} maxLength={100} />
            </label>
          </div>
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
