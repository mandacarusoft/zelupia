# Desenvolvimento

Ambiente: Windows, Node 24.19.0, npm 11.17.0, Git 2.55.0, Ubuntu-24.04/WSL2, Docker 29.10.0 e Supabase CLI 3.2.0. Instalações anteriores foram autorizadas pelo usuário. Binário Linux do CLI verificado por SHA-256 em .tools, ignorado pelo Git.

npm run db:start inicia o ambiente e mantém o WSL ativo em processo discreto. npm run db:stop para a stack com backup em volumes e encerra somente o processo de manutenção do projeto. Não cria tarefa de início do Windows nem muda execution policy persistente; Bypass vale só para o processo do wrapper local.

npm run db:env escreve somente URL/chave pública em .env.local. Não copiar chaves administrativas para VITE_*. Reiniciar Vite quando o ambiente mudar. Tipos de src/types/database.ts são gerados, não editados manualmente.

npm run db:accounts prepara três contas Auth locais; senhas aleatórias ficam exclusivamente em .tools/acessos.local.txt e .tools/accounts.local.json. Vite bloqueia .tools por HTTP. Não imprimir senhas/tokens em logs nem incluir no SQL/bundle/repositório. Essas contas são para desenvolvimento e não devem ser migradas.

Verificações no README: lint, typecheck, cinco testes Vitest, 38 testes SQL, smoke de Auth/API, fluxo dos painéis/concorrência, recuperação de senha e build. Suítes de integração removem somente os dados temporários criados por elas. Roteiro manual em dashboard-testing.md.

Acesso visual: Computer Use leu a árvore acessível do cadastro no Chrome. O host DOM estava indisponível e as capturas de imagem falharam; não foi possível afirmar inspeção visual completa dos painéis. API/banco e respostas HTTP foram verificados.

Referência de WSL/systemd: https://learn.microsoft.com/en-us/windows/wsl/systemd. Configuração de acesso a arquivos do Vite: https://vite.dev/config/server-options#server-fs-deny.
