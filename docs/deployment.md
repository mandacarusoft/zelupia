# Implantação futura — não executar agora

Um projeto Vercel para SPA Vite: npm ci, npm run build, saída dist. Preparar rewrites priorizando arquivos estáticos e /api antes do fallback SPA, e headers compatíveis com os domínios reais de Auth/API. Validar recarga e acesso direto às rotas. Nenhum vercel.json não testado foi incluído. GitHub Actions fica para etapa posterior.

Supabase futuro:
1. Criar projeto hospedado somente quando solicitado.
2. Configurar Auth, URLs de retorno e variáveis por ambiente.
3. Revisar e aplicar migrations versionadas.
4. Testar RLS com contextos reais de usuários, acesso cruzado, autoelevação, escrita direta e concorrência.
5. Transferir dados, usuários e arquivos separadamente se necessário; migrations não os transferem automaticamente.

Nenhuma conexão Vercel ou Supabase hospedado, deploy ou push foi realizado.
