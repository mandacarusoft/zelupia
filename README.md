# Zelupia

Aplicação web mobile-first com React, TypeScript strict, Vite, Tailwind e **PostgreSQL/Supabase locais**.

## Executar no Windows

```sh
npm ci
npm run db:start
npm run db:env
npm run dev
```

O Docker Engine está instalado no Ubuntu-24.04/WSL2. Não é necessário Docker Desktop. O Supabase CLI 3.2.0 está fixado no projeto; a execução do banco usa o binário Linux verificado em .tools/supabase. Se o ambiente precisar ser reinstalado, veja docs/database.md.

- App: http://127.0.0.1:5173 (confira a porta indicada pelo Vite).
- Painel do banco, Supabase Studio: http://127.0.0.1:54323
- API: http://127.0.0.1:54321
- PostgreSQL: 127.0.0.1:54322, banco postgres, container supabase_db_zelupia.
- E-mails de teste: http://127.0.0.1:54324

As portas publicadas estão vinculadas a 127.0.0.1. Nenhum banco remoto, deploy ou push.

## Banco e SQL para uso futuro

- database/zelupia.sql: estrutura consolidada, relacionamentos, constraints, índices, funções, grants e RLS.
- database/seed.sql: exemplos fictícios, separados da estrutura.
- supabase/migrations: fonte versionada das alterações.
- src/types/database.ts: tipos gerados do banco local, não editados manualmente.

O SQL usa Supabase Auth (auth.users e auth.uid()). Deve ser aplicado em uma instância Supabase nova, que já provisiona os schemas e roles necessários; não é um instalador da infraestrutura Supabase em PostgreSQL puro. Não reaplique o consolidado em banco já inicializado: use migrations pendentes.

```sh
npm run db:status
npm run db:migrate
npm run db:seed
npm run db:types
npm run db:export
npm run db:stop
```

Parar preserva os dados em volumes Docker. Não execute db reset nem remova volumes para reiniciar o ambiente.

## O que funciona

Catálogo, categorias, busca sem acentos, cidade, ordenação por nome/preço e detalhes vêm do PostgreSQL pela API Supabase. Filtros e paginação são executados no servidor; não há fallback silencioso para fixtures. Falhas de conexão têm estado de erro e tentativa novamente.

O seed contém cinco espaços, cinco profissionais, dez serviços e 25 períodos semanais, todos fictícios. Não contém usuários ou senhas. Foram removidas as avaliações e vagas fictícias; não há confirmação de reserva. O serviço Auth está configurado e testado, mas sua interface de cadastro/login fica para a próxima entrega.

## Verificar

```sh
npm run lint
npm run typecheck
npm test
npm run db:test
npm run db:smoke
npm run build
```

O db:test executa 38 verificações de RLS e integridade em transação com rollback. O db:smoke cria duas contas descartáveis no Auth local, valida sessões e isolamento pela API com os tokens dos próprios usuários e remove apenas essas contas ao terminar. Não usar esse teste em banco remoto.

Teste manual: abrir em celular/desktop, buscar essencia e pedicure, alternar categorias e cidades, ordenar por menor preço e abrir os serviços. Pare o banco e use Tentar novamente para conferir o estado de erro. Reinicie-o para recuperar o catálogo. Navegue também com Tab e Enter.

Documentação: docs/database.md, docs/architecture.md, docs/development.md, docs/decisions.md, docs/progress.md e docs/deployment.md.

Arquivo único para desenvolvimento novo: database/zelupia-completo.sql (estrutura e exemplos fictícios).
