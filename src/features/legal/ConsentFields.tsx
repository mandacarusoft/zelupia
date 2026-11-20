import { Link } from 'react-router-dom';

/** Aceite obrigatório dos Termos de Uso e da Política de Privacidade. Os links abrem em nova aba. */
export function TermsConsent({ forBusiness = false }: { forBusiness?: boolean }) {
  return (
    <label className="consent-option">
      <input type="checkbox" name="accept_terms" required />
      <span>
        <strong>
          Li e aceito os{' '}
          <Link to="/termos" target="_blank" rel="noopener">
            Termos de Uso
          </Link>{' '}
          e a{' '}
          <Link to="/privacidade" target="_blank" rel="noopener">
            Política de Privacidade
          </Link>{' '}
          da Zelupia.
        </strong>
        <span className="consent-required">* Obrigatório</span>
        <small>
          {forBusiness
            ? 'Declaro ter poderes para representar o estabelecimento e estou ciente das responsabilidades sobre os serviços anunciados e sobre os dados dos clientes atendidos.'
            : 'Estou ciente das regras de uso da plataforma e de como meus dados pessoais são tratados.'}
        </small>
      </span>
    </label>
  );
}

/** Autorização opcional de divulgação do estabelecimento em canais de marketing. */
export function MarketingConsent({
  checked,
  onChange,
  disabled = false,
}: {
  checked?: boolean;
  onChange?: (value: boolean) => void;
  disabled?: boolean;
}) {
  return (
    <label className="consent-option">
      <input
        type="checkbox"
        name="marketing"
        disabled={disabled}
        {...(onChange ? { checked, onChange: (event) => onChange(event.target.checked) } : {})}
      />
      <span>
        <strong>Autorizo a Zelupia a divulgar meu estabelecimento e meus serviços.</strong>
        <small>
          Autorizo a exibição do nome comercial, logotipo, fotos, endereço comercial, serviços, preços e horários em
          redes sociais, anúncios e demais canais de divulgação da Zelupia. Opcional: posso retirar essa autorização a
          qualquer momento nas configurações do espaço.
        </small>
      </span>
    </label>
  );
}
