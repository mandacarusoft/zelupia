# Arquitetura

Um repositório, package.json e app React/TypeScript strict/Vite/Tailwind. src/app contém shell/rotas; src/components contém navegação; src/features/catalog contém a interface e consultas do catálogo; src/lib/supabase.ts contém o cliente tipado. src/types/database.ts é gerado do PostgreSQL local.

O navegador acessa somente a API Supabase com chave pública, sob grants e RLS. Categorias e catálogo vêm do banco; search_catalog é uma função SQL SECURITY INVOKER paginada com campos públicos explícitos. Busca, cidade, categoria e ordenação são processados no servidor. Requisições obsoletas são abortadas; busca tem debounce de 220 ms. Detalhes consultam estabelecimento, serviços e profissionais com limites.

PostgreSQL/Auth/REST estão em containers locais no Ubuntu/WSL2. Scripts versionados iniciam/param a stack e exportam somente a configuração pública para .env.local. Sem Express, backend separado ou endpoint duplicando Supabase. Serviços adicionais desnecessários ficam desligados.

Modelo e limites de segurança em database.md. Escrita de agenda fica fechada até RPC transacional validada. Perfil privado, vínculos por estabelecimento e catálogo público não compartilham dados sensíveis. Não há role global.
