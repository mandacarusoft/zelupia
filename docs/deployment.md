# Implantação futura — não executar agora

Um projeto Vercel para SPA Vite: npm ci, npm run build, saída dist. Preparar rewrites priorizando arquivos estáticos e /api antes do fallback SPA, e headers compatíveis com os domínios reais de Auth/API. Validar recarga e acesso direto às rotas. Nenhum vercel.json não testado foi incluído. GitHub Actions fica para etapa posterior.

Supabase futuro:
1. Criar projeto hospedado somente quando solicitado.
2. Configurar Auth, URLs de retorno e variáveis por ambiente.
3. Revisar e aplicar migrations versionadas.
4. Testar RLS com contextos reais de usuários, acesso cruzado, autoelevação, escrita direta e concorrência.
5. Transferir dados, usuários e arquivos separadamente se necessário; migrations não os transferem automaticamente.

Nenhuma conexão Vercel ou Supabase hospedado, deploy ou push foi realizado.

## Segurança de sessão (antes de publicar)

- **Cabeçalhos**: `public/_headers` traz CSP, HSTS, X-Frame-Options, nosniff, Referrer-Policy e Permissions-Policy (Netlify/Cloudflare Pages). Em outra hospedagem, configure os mesmos valores. Se o domínio do Supabase não for `*.supabase.co`, ajuste `connect-src` e `img-src`.
- **Supabase hospedado** (Authentication → Settings), espelhando `supabase/config.toml`:
  - Senha: mínimo 10, com minúscula, maiúscula e número; ativar *Leaked password protection* (plano Pro).
  - Sessões: *Time-box* 30 dias e *Inactivity timeout* 8 h (plano Pro). Sem o Pro, valem só a saída automática do app e a rotação de tokens.
  - MFA: habilitar TOTP.
- A sessão termina ao fechar o navegador (todas as abas). O app também sai sozinho após 30 min parado (cliente e Super Admin) ou 2 h (dono e funcionário), com aviso 1 min antes.
- PIX, equipe e assinaturas exigem senha (ou código das duas etapas) confirmada nos últimos 10 minutos, conferido no banco (`private.require_recent_auth`).
- Super Admin precisa ativar a verificação em duas etapas para entrar em `/admin`.
- Login: 5 senhas erradas seguidas bloqueiam a conta por 2 minutos (hook `private.hook_password_verification_attempt`). No hospedado: Authentication → Hooks → *Password Verification Attempt* → Postgres → `private.hook_password_verification_attempt` (recurso dos planos Team/Enterprise). Limite por IP em Authentication → Rate Limits (15 logins a cada 5 min).
