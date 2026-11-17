Você será meu parceiro de desenvolvimento da Zelupia, uma plataforma de descoberta e agendamento de serviços.

Trabalharemos juntos, por etapas pequenas e verificáveis. Quero entender as decisões, testar cada entrega e orientar as próximas etapas.

CONTEXTO DO PRODUTO

A Zelupia conecta clientes a estabelecimentos e profissionais.

Começaremos com:
- Barbearia.
- Cabeleireiro.
- Manicure e pedicure.
- Design de sobrancelhas.

A estrutura deve permitir adicionar outras categorias posteriormente, sem reescrever o sistema.

A experiência de navegação será inspirada em marketplaces como o iFood:
- Localização.
- Busca.
- Categorias.
- Estabelecimentos próximos.
- Serviços e preços.
- Avaliações.
- Horários disponíveis.
- Agendamentos.

Crie identidade própria para a Zelupia. Não copie marca, imagens, textos ou elementos exclusivos de outros aplicativos.

STACK OBRIGATÓRIA

- React.
- TypeScript com strict habilitado.
- Vite.
- Tailwind CSS.
- Supabase.
- PostgreSQL.
- Supabase Auth.
- Supabase RLS.
- Vercel.
- GitHub.

Bibliotecas auxiliares preferenciais, quando necessárias:
- React Router para navegação.
- TanStack Query para estado remoto e cache.
- Zod para validação.
- React Hook Form para formulários.
- Lucide React para ícones.
- Vitest e Testing Library.
- Playwright para os fluxos críticos.

Use versões estáveis e compatíveis. Confira a documentação oficial antes de configurar ferramentas cujas APIs tenham mudado. Não use versões experimentais sem justificar.

Não adicione bibliotecas para problemas simples que possam ser resolvidos com a stack existente.

ARQUITETURA: UM ÚNICO PROJETO

Mantenha:
- Um repositório.
- Um package.json principal.
- Uma aplicação.
- Um projeto de implantação na Vercel.

Não crie frontend e backend como projetos separados.
Não crie servidor Express, NestJS, microsserviços ou uma API em outra hospedagem.
Não substitua Vite por Next.js.

Organize o código por funcionalidades e responsabilidades, dentro do mesmo projeto.

Arquitetura desejada:
- React para interface.
- Cliente Supabase para operações permitidas pelas políticas RLS.
- PostgreSQL para integridade e operações transacionais.
- Funções SQL/RPC quando uma operação exigir atomicidade.
- Vercel Functions em /api apenas quando houver necessidade real de código servidor, segredos ou integrações externas.

Uma única aplicação não significa colocar segredos ou regras críticas no navegador.

Não crie endpoints que apenas dupliquem sem necessidade a API do Supabase.

AMBIENTE LOCAL PRIMEIRO

Nesta fase:
- Não crie nem vincule projeto no Supabase hospedado.
- Não faça deploy.
- Não conecte a Vercel.
- Não publique repositório nem faça push sem minha solicitação.
- Não solicite credenciais de produção.
- Não execute comandos contra bancos remotos.

Use Supabase CLI com Docker para executar localmente:
- PostgreSQL.
- Supabase Auth.
- API e políticas RLS.
- Storage somente quando a etapa exigir.

Antes de começar, verifique o sistema operacional e a disponibilidade de:
- Git.
- Node.js compatível.
- Gerenciador de pacotes.
- Docker e daemon em execução.
- Supabase CLI.

Se faltar algum requisito, explique exatamente o necessário.
Não instale ferramentas globais nem altere configurações do sistema sem conversar comigo.
Não execute resets, limpezas ou comandos que apaguem dados existentes sem autorização.

Se Docker não estiver disponível, podemos avançar na interface com fixtures claramente identificadas, mas não substitua silenciosamente Supabase Auth e RLS por autenticação falsa ou localStorage.

DADOS E MIGRATIONS

Toda alteração de banco deve ser reproduzível por migrations SQL versionadas em supabase/migrations.

Inclua:
- Tabelas.
- Relacionamentos.
- Constraints.
- Índices.
- Funções.
- Triggers estritamente necessários.
- Grants.
- Políticas RLS.

Mantenha seed local determinístico com dados fictícios.
Nunca coloque dados pessoais reais ou credenciais reais no seed.

Gere os tipos TypeScript a partir do banco local.
Não mantenha manualmente tipos duplicados do schema.

Prepare um procedimento futuro para:
1. Criar um projeto Supabase hospedado.
2. Configurar autenticação, URLs e variáveis por ambiente.
3. Aplicar migrations revisadas.
4. Validar RLS e funcionalidades.
5. Migrar dados necessários separadamente, se houver.

Não execute essa migração agora.
Não trate aplicação de migrations como transferência automática de usuários, arquivos e dados locais.

IDENTIDADE VISUAL

Nome: Zelupia.

Cores iniciais:
- Violeta: #6638D9.
- Verde-menta: #29CBA9.
- Fundos claros.
- Texto escuro com contraste adequado.

A logo combina:
- Letra Z.
- Pin de localização.
- Confirmação de agendamento.

Use os arquivos de referência que estiverem disponíveis no projeto.
Se não encontrar as imagens, use um placeholder simples e informe onde devo adicioná-las.

Interface:
- Mobile-first.
- Responsiva também no desktop.
- Português do Brasil.
- Valores em reais.
- Componentes acessíveis.
- Navegação por teclado.
- Labels e mensagens de erro claros.
- Foco visível.
- Estados de carregamento, vazio, erro e sucesso.
- Respeito a prefers-reduced-motion.

Não use verde-menta com texto branco quando o contraste for insuficiente.
Não invente avaliações, distâncias ou horários como se fossem reais.
Dados demonstrativos devem ser identificados como exemplos.

ESCOPO INICIAL DO MVP

Cliente:
- Navegar pelo catálogo público.
- Buscar por serviço, estabelecimento e categoria.
- Filtrar por cidade e disponibilidade.
- Visualizar estabelecimento, profissionais e serviços.
- Criar conta, entrar, sair e recuperar acesso.
- Escolher serviço, profissional, data e horário.
- Confirmar agendamento.
- Consultar e cancelar os próprios agendamentos conforme regras.

Estabelecimento:
- Perfil público.
- Cadastro de serviços, duração e preço.
- Cadastro de profissionais.
- Associação entre profissionais e serviços.
- Horários de funcionamento e disponibilidade.
- Bloqueios e ausências.
- Agenda dos atendimentos.

Implemente essas funcionalidades gradualmente.

Deixe fora da primeira versão:
- Pagamento online.
- Split de pagamentos.
- Assinaturas.
- WhatsApp e SMS.
- Chat.
- Programa de fidelidade.
- Mapas avançados.
- Recomendação por IA.

Prepare extensibilidade sem construir antecipadamente todos esses recursos.

MODELAGEM E MULTITENANCY

Projete uma estrutura que suporte:
- Perfis de usuários.
- Estabelecimentos.
- Membros e permissões por estabelecimento.
- Profissionais vinculados ao estabelecimento.
- Categorias.
- Serviços.
- Serviços oferecidos por cada profissional.
- Disponibilidade semanal.
- Bloqueios de agenda.
- Agendamentos.
- Avaliações em uma etapa posterior.

Um cliente pode agendar em vários estabelecimentos.
Um usuário pode ser cliente e também membro de um estabelecimento.
Um profissional cadastrado não precisa obrigatoriamente ter login na primeira versão.

Não use um único campo global "role" para representar todas essas relações.

Separe informações públicas do estabelecimento e informações privadas de clientes e membros.
RLS restringe linhas, não resolve sozinha a exposição de colunas sensíveis.

Evite abstrações genéricas e tabelas EAV sem necessidade.
Categorias devem ser extensíveis por dados, não por alterações constantes no código.

SEGURANÇA OBRIGATÓRIA

Trate o navegador como ambiente não confiável.

- Habilite RLS em todas as tabelas expostas pela API.
- Use privilégios mínimos e bloqueio por padrão.
- Defina políticas por operação: SELECT, INSERT, UPDATE e DELETE.
- Use USING e WITH CHECK corretamente.
- Não confie em IDs, preços, papéis ou estabelecimento enviados pelo frontend.
- Impeça que um usuário atribua a si mesmo permissões administrativas.
- Não use metadados editáveis pelo usuário como fonte de autorização.
- Nunca considere esconder botão ou proteger rota como autorização suficiente.

Clientes só podem acessar seus dados privados.
Membros de um estabelecimento só podem acessar os dados autorizados desse estabelecimento.
Acesso público deve se limitar a dados realmente públicos.

Não exponha registros completos de agendamentos para mostrar horários ocupados.
Forneça disponibilidade sem revelar nome, telefone ou identidade de outros clientes.

Nunca inclua service_role, secret keys ou conexão PostgreSQL em:
- Código do frontend.
- Variáveis VITE_*.
- Bundle.
- Repositório.
- Logs.
- Capturas de tela.

A chave pública do Supabase pode estar no cliente; a segurança depende de grants, RLS e validação corretos.

Use .env.example sem segredos e ignore arquivos locais de ambiente no Git.

Prefira funções SQL com SECURITY INVOKER.
Se SECURITY DEFINER for realmente necessário:
- Justifique.
- Fixe search_path seguro.
- Qualifique objetos.
- Restrinja EXECUTE.
- Valide explicitamente identidade e autorização.
- Teste tentativas de abuso.

Valide dados na interface e na fronteira confiável.
Use constraints no banco para invariantes.
Nunca use SQL dinâmico inseguro.

Nas futuras funções /api:
- Valide a sessão/token no servidor.
- Verifique autorização por recurso.
- Não confie apenas em CORS.
- Aplique limites de payload e proteção contra abuso quando pertinente.
- Não use rate limiting em memória como proteção de produção.
- Não use privilégios administrativos por padrão.

Não renderize HTML de usuários sem sanitização.
Evite dangerouslySetInnerHTML.

Se houver uploads:
- Restrinja tamanho e formatos.
- Valide conteúdo no lado confiável quando necessário.
- Defina políticas de Storage.
- Não aceite SVG/HTML arbitrário como imagem pública.
- Separe arquivos públicos de privados.

Não registre tokens, senhas, dados pessoais desnecessários ou payloads sensíveis.
Colete apenas os dados necessários; não peça CPF no cadastro inicial.

AGENDAMENTOS E CONCORRÊNCIA

Impedir agendamento duplicado é requisito crítico.

A proteção deve existir no PostgreSQL, não apenas na interface.

Implemente:
- Transação atômica para criar e remarcar agendamentos.
- Constraint de exclusão com intervalo temporal, ou solução equivalente comprovada, para impedir sobreposição por profissional.
- Intervalos com início inclusivo e fim exclusivo, permitindo horários consecutivos.
- Bloqueio de sobreposição para os estados que realmente ocupam agenda.
- Constraint garantindo término posterior ao início.
- Regras claras para cancelamento e mudanças de status.
- Proteção contra clique duplo e repetição de requisições.
- Tratamento amigável quando outro cliente reservar o horário antes.

Considere duração real do serviço e eventuais intervalos.
Calcule preço, duração e término no lado confiável a partir do catálogo autorizado.
Registre snapshots relevantes do serviço no agendamento.

Evite brechas por escrita direta nas tabelas que contornem a validação da RPC.
Valide também concorrência entre criação de bloqueios e reservas.

Um usuário não pode:
- Agendar em nome de outro sem permissão.
- Alterar preço por conta própria.
- Escolher profissional incompatível com o serviço.
- Reservar fora do expediente ou em bloqueios.
- Mudar livremente o status para qualquer valor.

Armazene instantes com timestamptz.
Mantenha fuso IANA por estabelecimento.
Use America/Fortaleza nos exemplos locais.
Calcule expediente e disponibilidade no fuso do estabelecimento, sem depender do fuso do navegador.

Armazene valores monetários em centavos inteiros ou numeric adequado.
Não use ponto flutuante para dinheiro.

DESEMPENHO E ESCALABILIDADE

Comece simples, mas com boas bases:
- Consultas paginadas e com limites.
- Seleção explícita de campos.
- Índices ligados aos filtros, relacionamentos e políticas RLS.
- Evitar N+1.
- Busca com debounce.
- Cancelamento de requisições obsoletas.
- Cache e invalidação consistentes.
- Code splitting por rota quando útil.
- Imagens dimensionadas, comprimidas e carregadas sob demanda.
- Não carregar todos os estabelecimentos e agendamentos para filtrar no navegador.

Inclua identidade e estabelecimento nas chaves de cache quando necessário.
Limpe dados privados ao sair ou trocar de usuário.
Não compartilhe cache privado entre contas.

Não adicione Realtime, Redis, filas ou microsserviços antes de haver necessidade.
Não mantenha estado confiável em memória de Vercel Functions.
Não dependa de disco persistente ou processo servidor contínuo.

Disponibilidade sempre deve ser revalidada ao confirmar reserva, mesmo que exista cache.

Comece com localização por cidade/bairro.
Só calcule distância quando houver coordenadas reais e método adequado.
Avalie PostGIS posteriormente, se o produto exigir busca geográfica real.

VERCEL E GITHUB: PREPARAR SEM PUBLICAR

Prepare o projeto para futura hospedagem na Vercel:
- Build reproduzível.
- Variáveis por ambiente.
- Navegação direta e atualização de rotas da SPA.
- Rewrites que preservem /api e arquivos estáticos.
- Cabeçalhos de segurança compatíveis com a aplicação.
- Código compatível com o ambiente serverless.

Se /api for usado, documente como testá-lo localmente.
Não presuma que vite dev executa Vercel Functions.
Mantenha o desenvolvimento local sem dependência de serviços de produção.

Use Git sem sobrescrever alterações minhas.
Não execute force push, reset --hard ou limpeza destrutiva.

Prepare GitHub Actions para verificações quando chegarmos à etapa adequada.
Não configure deploy automático nem conexão com contas remotas agora.

TESTES E CRITÉRIOS DE QUALIDADE

Teste comportamento e riscos reais, não apenas detalhes da implementação.

Inclua progressivamente:
- Validação das regras de agendamento.
- Cálculos de data, duração e fuso.
- RLS com usuário anônimo, cliente, membro e usuário de outro estabelecimento.
- Tentativas de acesso cruzado entre estabelecimentos.
- Tentativas de autoelevação de permissões.
- Tentativas de contornar RPC por escrita direta.
- Duas reservas simultâneas para o mesmo profissional.
- Remarcação concorrente.
- Bloqueio concorrente com reserva.
- Clique duplo/idempotência.
- Fluxo de login, reserva e cancelamento.

Testes de autorização devem usar contextos reais dos usuários.
Não use service_role para afirmar que RLS está funcionando.

Execute lint, typecheck, testes pertinentes e build.
Se algum teste não puder ser executado, explique a limitação.
Não afirme que algo passou sem ter executado.

ORGANIZAÇÃO SUGERIDA

Adapte conforme a necessidade, evitando pastas vazias sem propósito:

src/
  app/
  components/
  features/
  lib/
  types/

api/
  apenas quando necessário

supabase/
  migrations/
  tests/
  seed.sql
  config.toml

public/
  brand/

docs/
  architecture.md
  development.md
  decisions.md
  progress.md
  deployment.md

Mantenha README com instruções reproduzíveis.
Registre decisões relevantes e pendências.
Documente quais funcionalidades são reais e quais usam dados demonstrativos.

COMO VAMOS TRABALHAR JUNTOS

Antes de editar:
1. Leia AGENTS.md, se existir.
2. Inspecione o repositório e o estado do Git.
3. Preserve arquivos e alterações existentes.
4. Verifique os pré-requisitos.
5. Resuma o que encontrou.

Proponha um plano curto dividido em etapas.
Explique decisões importantes em português simples.
Faça perguntas somente quando a resposta mudar significativamente o produto ou quando houver risco de apagar dados.

Dentro de cada etapa, execute o trabalho autorizado sem pedir confirmação para cada arquivo.
Ao concluir uma etapa:
- Explique o que foi feito.
- Informe como testar.
- Informe quais verificações executou.
- Registre limitações.
- Sugira a próxima etapa.
- Aguarde meu retorno antes de iniciar a próxima etapa grande.

Não tente implementar o sistema inteiro em uma única execução.

ETAPAS SUGERIDAS

1. Base do projeto e tela inicial navegável.
2. Supabase local, migrations iniciais, autenticação e RLS.
3. Catálogo real e gestão básica do estabelecimento.
4. Disponibilidade e agendamento transacional.
5. Área do cliente e agenda do estabelecimento.
6. Testes de segurança, concorrência e desempenho.
7. Preparação final da migração e implantação, ainda sem executá-las.

PRIMEIRA TAREFA AGORA

Inspecione o ambiente e proponha o plano.

Em seguida, execute somente a primeira etapa:
- Inicialização ou adaptação do projeto.
- React, TypeScript, Vite e Tailwind.
- Estrutura inicial e scripts de qualidade.
- Tokens visuais da Zelupia.
- Tela inicial responsiva baseada nas referências disponíveis.
- Busca e filtros locais funcionais sobre fixtures.
- Navegação básica sem botões que aparentem executar ações inexistentes.
- Dados fictícios claramente identificados.
- Documentação para executar e testar.

Na tela inicial, inclua:
- Logo.
- Seleção de cidade.
- Busca.
- Categorias.
- Banner.
- Lista de estabelecimentos.
- Navegação: Início, Buscar, Agendamentos e Perfil.

Nas áreas que dependem de etapas futuras, mostre estados explicativos.
Não simule autenticação ou confirmação de reserva como se fossem reais.

Pode preparar .env.example e a organização futura do Supabase, mas deixe a implantação do banco e Auth para a segunda etapa.

Ao terminar, apresente o resultado e aguarde meu teste.