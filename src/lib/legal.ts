// Versão vigente dos Termos de Uso e da Política de Privacidade.
// Deve ser igual a private.current_legal_version() no banco. Ao alterar o texto dos
// documentos de forma relevante, troque a versão aqui e crie uma migration que a atualize.
export const LEGAL_VERSION = '2026-11-20';
export const LEGAL_UPDATED_AT = '20 de novembro de 2026';

// Dados da empresa exibidos nos documentos. Substitua os valores entre colchetes
// antes de publicar; enquanto houver colchetes, as páginas mostram aviso de rascunho.
export const LEGAL_COMPANY = {
  brand: 'Zelupia',
  legalName: '  Zelupia Agendamentos',
  document: '[CNPJ ou CPF do responsável]',
  address: 'Distrito Canauna',
  contactEmail: 'ItinhoCanauna@gmail.com',
  dpoName: '[NOME DO ENCARREGADO DE DADOS]',
  dpoEmail: '[E-MAIL DO ENCARREGADO DE DADOS]',
  forumCity: 'Ipaumirim/CE',
};

export const legalHasPlaceholders = () => Object.values(LEGAL_COMPANY).some((value) => value.startsWith('['));
