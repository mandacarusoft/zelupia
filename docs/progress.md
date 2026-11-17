# Progresso

## Etapa 1

Interface mobile-first, logo, tokens visuais, busca, categorias, detalhes, navegação e documentação entregues.

## Banco local

Instalados Docker Engine no Ubuntu/WSL e Supabase CLI 3.2.0 verificado. PostgreSQL 17, Auth, REST, Studio e e-mails de teste ativos localmente. Migration inicial aplicada: nove tabelas, FKs compostas, índices, constraints, funções SECURITY INVOKER, grants e RLS. Seed fictício determinístico aplicado. SQL consolidado e seed disponíveis em database/.

Catálogo e detalhes agora consultam o PostgreSQL pela API Supabase, com tipos gerados, busca/ordenação/paginação no servidor e estados de carregamento/erro. Não há mais fallback em memória nem avaliações/vagas inventadas. Contas Auth foram testadas por API; a interface de login ainda não foi implementada.

38 testes SQL e smoke test com duas sessões Auth reais passaram. As contas descartáveis foram removidas. Testes Vitest e verificações do frontend descritos no README. Validação visual no navegador não foi executada porque o host de acesso estava indisponível.

Pendente: interface de contas, gestão autorizada do catálogo, RPC transacional de reservas, remarcação/cancelamento e testes completos de concorrência. Escrita direta na agenda permanece bloqueada. Nada foi publicado ou vinculado a serviços remotos.
