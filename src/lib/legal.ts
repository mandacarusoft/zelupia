// Versão vigente dos Termos de Uso e da Política de Privacidade.
// Deve ser igual a private.current_legal_version() no banco. Ao alterar o texto dos
// documentos de forma relevante, troque a versão aqui e crie uma migration que a atualize.
export const LEGAL_VERSION = '2026-11-20';
export const LEGAL_UPDATED_AT = '20 de novembro de 2026';

// Dados públicos configurados por ambiente (ver .env.production.example).
// Os fallbacks servem apenas para desenvolvimento; build:production exige os dados reais.
export const LEGAL_COMPANY = {
  brand: 'Zelupia',
  legalName: import.meta.env.VITE_LEGAL_NAME || 'Zelupia Agendamentos',
  document: import.meta.env.VITE_LEGAL_DOCUMENT || '[CNPJ ou CPF do responsável]',
  address: import.meta.env.VITE_LEGAL_ADDRESS || 'Distrito Canauna',
  contactEmail: import.meta.env.VITE_LEGAL_CONTACT_EMAIL || 'ItinhoCanauna@gmail.com',
  dpoName: import.meta.env.VITE_LEGAL_DPO_NAME || '[CONTATO DE PRIVACIDADE]',
  dpoEmail: import.meta.env.VITE_LEGAL_DPO_EMAIL || '[E-MAIL DE PRIVACIDADE]',
  forumCity: import.meta.env.VITE_LEGAL_FORUM_CITY || 'Ipaumirim/CE',
};

export const legalHasPlaceholders = () => Object.values(LEGAL_COMPANY).some((value) => value.startsWith('['));
