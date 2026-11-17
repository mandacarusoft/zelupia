# Desenvolvimento

Requisitos ativos: Windows, Git 2.55.0, Node 24.19.0, npm 11.17.0, Ubuntu-24.04/WSL2, Docker Engine 29.10.0 e Supabase CLI 3.2.0. Banco gerenciado pelos scripts npm run db:* descritos no README. Ferramentas foram instaladas mediante autorização explícita do usuário.

npm ci instala dependências travadas. npm run db:start e npm run db:env preparam API/configuração local; npm run dev inicia a interface. Não editar src/types/database.ts manualmente. Sempre executar npm run db:types após migrations e reiniciar Vite quando .env.local mudar.

.env.local contém somente a URL e chave pública de desenvolvimento; é ignorado pelo Git. Nunca colocar chaves administrativas, service_role ou conexão PostgreSQL em VITE_*. .tools armazena binários temporários e diagnósticos locais ignorados. A saída de inicialização é filtrada para não gravar chaves administrativas.

Verificações: lint, typecheck, Vitest, db:test, db:smoke e build. db:test roda em transação com rollback; db:smoke usa contas Auth descartáveis e limpa somente as criadas na execução. Conferência visual pelo navegador automatizado permanece indisponível nesta sessão; seguir o roteiro manual do README.

O wrapper db:start mantém um processo WSL discreto enquanto o banco está em uso, pois serviços systemd sozinhos não mantêm a distribuição viva. db:stop encerra apenas o processo pertencente ao projeto após parar os containers. Nenhuma tarefa de inicialização do Windows foi criada. Referência: https://learn.microsoft.com/en-us/windows/wsl/systemd.
