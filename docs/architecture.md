# Arquitetura

Uma aplicação React/TypeScript strict/Vite/Tailwind, um package.json e um repositório. Supabase/PostgreSQL/Auth/REST executam localmente no Docker do Ubuntu/WSL. Sem Express, backend paralelo ou serviço hospedado.

## Interface

src/app define rotas públicas e áreas autenticadas. src/features/auth mantém sessão real e acessos; account contém cadastro do espaço e perfil; catalog contém descoberta e detalhes; booking contém disponibilidade, reserva e histórico; dashboard contém administração e gestão. src/lib centraliza cliente Supabase, erros, datas e carregamento remoto. Tipos em src/types/database.ts são gerados do banco.

As áreas maiores são carregadas por rota com lazy/Suspense. ErrorBoundary trata falhas de renderização. useRemote inclui usuário/recurso na chave, limpa dados antigos ao trocar a chave e aborta respostas obsoletas. O guard de rota melhora UX; a autorização final permanece no banco.

## Banco e privilégios

Tabelas públicas possuem RLS e grants mínimos. Perfis são privados por usuário; estabelecimentos e catálogo publicados são públicos. Membros possuem permissões por espaço, sem role global. private.platform_admins concede administração da Zelupia por provisionamento confiável local; não é editável pelo navegador nem controlada por user_metadata.

As funções públicas são SECURITY INVOKER. Operações que precisam ultrapassar o acesso de leitura do usuário delegam a funções SECURITY DEFINER em private, schema não exposto pela Data API. Isso permite gravação atômica sem conceder INSERT/UPDATE direto à agenda. Cada operação valida auth.uid e acesso ao recurso, fixa search_path vazio, qualifica tabelas e recebe EXECUTE explícito. Helpers internos não são executáveis pelos clientes. Slots são uma exceção pública deliberada: só retornam início/fim livres de espaços publicados, sem identidades de clientes.

private.audit_log registra ator, ação, recurso e data, sem payload de formulários, tokens ou senhas. private.reschedule_requests garante idempotência de remarcação. Clientes só leem seu perfil; espaços obtêm nome/telefone estritamente dos atendimentos de sua agenda; lista global de clientes e atividade exige administração.

## Concorrência

calendar_entries reúne reservas e bloqueios sob uma constraint GiST de exclusão por profissional e intervalo [início,fim). Reservas bloqueiam a linha do profissional antes de revalidar expediente, ocupação, publicação, serviço, duração/intervalo e fuso. Alterações de expediente, vínculos e bloqueios usam o mesmo lock de profissional. Serviço/preço e espaço são lidos sob lock compartilhado na confirmação.

O banco deriva snapshots e término a partir do catálogo; preço e duração apresentados são apenas comparados ao valor confiável. Solicitações de reserva e remarcação têm chaves de idempotência. Cancelamento é idempotente e valida a antecedência. Remarcação é transacional. Atualizações da agenda nunca são permitidas diretamente pelo cliente.

## Desenvolvimento e exposição

Somente chave pública e URL locais em .env.local. Os acessos de exemplo ficam em .tools e não integram Git, bundle nem SQL. server.fs.deny bloqueia .tools, ambientes, scripts, SQLs e configurações de banco pelo servidor Vite. A produção servirá apenas dist e terá configuração própria, a planejar depois.
