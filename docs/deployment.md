# Preparação e publicação em produção

A branch prepara a aplicação para Vercel + Supabase hospedado. Criar/vincular serviços,
executar comandos contra banco remoto, fazer push e publicar são etapas separadas.
Não há deploy automático neste repositório.

## Validação local reproduzível

Requisitos: Node.js 22.12+ (ou 24.0+), npm e Docker em execução. Supabase CLI 3.4.0 e
Playwright estão fixados no package-lock. No Linux/macOS ou terminal WSL:

```sh
npm ci
npm run db:start
npm run db:env
npm run db:check
npm run db:test:restore
npm run format:check
npm run lint
npm run typecheck
npm test
npm run build
npx --no-install playwright install chromium
npm run test:e2e
```

No Windows, os comandos db:* mantêm o wrapper WSL existente (Ubuntu-24.04).
É necessário instalar as dependências também no ambiente Linux que executa o wrapper.
A CLI usa apenas o alvo local; os scripts de integração recusam URLs remotas.
O executor SQL usa diretamente o contêiner local e verifica o resultado TAP e o
plano final: falhas de asserção causam saída não zero, mesmo quando o psql retorna 0.

Portas da configuração atual: API 55431, PostgreSQL 55432, Studio 55434, Mailpit 55435.
Instalações antigas podem continuar em 54321–54324. Não mude somente o .env para
outro banco: confira primeiro `npm run db:status` e o histórico de migrations.

### Banco existente e preservação de dados

Antes de atualizar o ambiente existente, faça `npm run db:backup` e copie os objetos
dos buckets separadamente. O dump fica em supabase/backups, ignorado pelo Git e com
permissões restritas. O exportador `db:export` contém apenas schema/seed, não é backup.

Pare a stack com `npm run db:stop` (preserva volumes); inicie com `npm run db:start`
para provisionar os serviços habilitados, inclusive Storage. Execute `npm run db:migrate`,
`npm run db:env` e todas as verificações. Não use reset, prune ou remoção de volumes.
Se houver diferença de versão/configuração que impeça a retomada, restaure o backup
em uma stack separada e valide antes de substituir a instalação existente.

Para uma stack de teste isolada, os scripts aceitam LOCAL_SUPABASE_WORKDIR,
LOCAL_DB_CONTAINER, LOCAL_ENV_FILE e LOCAL_MAIL_URL. Estes valores devem apontar para
uma mesma stack local. Não permitem que a suíte seja usada contra produção.

## Configuração pública e build de produção

Copie `.env.production.example` para `.env.production.local` ou configure os campos
no ambiente correspondente da Vercel. Dados legais são públicos e aparecem nos
termos e na política de privacidade. Não invente esses dados e não use contas de teste.

```sh
npm run check:production
npm run build:production
```

O build de produção bloqueia dados legais ausentes, URL local/insegura, chave
privilegiada e segredos VITE_*. URLs devem ser origens sem barra final. O domínio
padrão hospedado `<projeto>.supabase.co` é exigido porque a CSP está limitada a ele.
Para domínio Supabase personalizado, revise primeiro o validador e a CSP.
`npm run build` permanece disponível para testes locais e não aprova a publicação.

## Supabase hospedado (quando a publicação for autorizada)

1. Escolha região próxima dos usuários e capacidade compatível com a carga. Separe
   homologação de produção e configure alertas de uso/custo.
2. Aplique migrations versionadas em ordem, a partir de um backup verificado. Nunca
   aplique database/zelupia-completo.sql nem supabase/seed.sql em produção.
3. Auth: configure Site URL e redirects exatos do domínio HTTPS, inclusive
   `/redefinir-senha` e `/perfil`. Ative confirmação de e-mail, SMTP próprio e teste
   entrega real de cadastro/recuperação. Confirmação desativada e Mailpit são locais.
4. Habilite TOTP, senha com mínimo de 10 caracteres, minúscula, maiúscula e número,
   rotação de refresh tokens, limites de login por IP e proteção contra abuso.
   Se disponível no plano contratado, configure proteção contra senhas vazadas e
   limites de sessão de 30 dias/8 h. A saída por inatividade no navegador não
   substitui limites de sessão conferidos no servidor.
5. Se o plano suportar o hook Password Verification Attempt, aponte para
   `private.hook_password_verification_attempt`. Sem ele, o bloqueio de cinco erros
   não é aplicado no Auth hospedado; valide a política alternativa antes de liberar.
6. Uma conta, um aparelho por vez: aponte o hook Custom Access Token para
   `private.hook_custom_access_token` e deixe a validade do token de acesso em 600 s
   (10 min), como em `supabase/config.toml`. Cada login derruba a sessão anterior em
   outro aparelho (abas do mesmo navegador continuam juntas); com duas etapas ativadas,
   só o login que acertar o código derruba a sessão anterior. Sem o hook, o app ainda
   desconecta o aparelho antigo, mas o token dele continua sendo renovado no Auth.
7. Provisione o administrador por um canal confiável. A nova migration exige fator
   MFA verificado e token aal2 para qualquer autorização administrativa. Sem MFA,
   `my_access` revela apenas o próprio vínculo para permitir cadastrar o autenticador.
8. Valide grants/RLS, isolamento entre estabelecimentos, acesso público aos buckets,
   upload e reserva concorrente com sessões reais em homologação. Faça teste de carga
   compatível com o tráfego esperado e revise Security/Performance Advisors.
9. Usuários, dados de negócio e arquivos são migrações separadas. Não transfira
   identidades locais de teste nem credenciais de demonstração.

## Vercel

- Um projeto na raiz, framework Vite, saída dist. `vercel.json` define npm ci e
  `npm run build:production`, cabeçalhos de segurança e fallback da SPA.
- As regras servem arquivos/funções existentes antes do fallback. /api desconhecida,
  assets ausentes e caminhos com extensão retornam 404 em vez de HTML.
- HTML/rotas usam no-store; assets gerados com hash usam cache imutável de um ano.
- Configure variáveis separadamente em Preview e Production. Use o Supabase de
  homologação nas prévias; nunca uma chave service_role no frontend.
- Desative publicação automática até configurar checks obrigatórios e validar o
  commit pretendido. A CI desta branch verifica frontend, banco e navegador sem
  tokens de produção. Depois de vincular Git/Vercel, confirme as configurações de
  auto-deploy no painel; a ausência de um workflow de deploy não as desativa.
- Após uma implantação de homologação autorizada, teste acesso direto e recarga de
  /perfil, /agendamentos, /admin e /espacos/:id. Confira CSP, HTTPS, imagens, login,
  TOTP, redirects por e-mail, reserva/cancelamento e ausência de dados de exemplo.
  A prévia local das regras não substitui essa conferência no domínio hospedado.

## Backup, recuperação e acompanhamento

Defina responsável, frequência de backup, retenção, perda aceitável de dados (RPO)
e prazo de recuperação (RTO) antes da abertura pública. Configure backups/PITR do
Supabase conforme o plano e copie objetos do Storage separadamente. Guarde os
backups fora do projeto com acesso restrito. Teste restauração em homologação.
`db:test:restore` verifica dump e restauração PostgreSQL em banco local descartável;
não verifica cópia de objetos do Storage nem a restauração no serviço hospedado.

Ative alertas de erros/uso no Supabase e na Vercel, monitor externo de disponibilidade
e canal de atendimento. Falhas inesperadas do frontend chegam hoje a reportError
(console do navegador); configure um coletor de erros com remoção de tokens e
informações pessoais se precisar de alertas centralizados do cliente. Uma implantação
não demonstra estabilidade: acompanhe erros, e-mails, latência e reservas após liberar.

Em incidente, reverta o frontend para o último build validado. Reversão do frontend
não reverte migrations. Preserve mudanças de schema compatíveis; correções de banco
são migrations novas. Restaurar dados exige decisão consciente sobre registros
criados depois do backup, nunca um reset automático.

Referências: [configuração Vercel](https://vercel.com/docs/project-configuration),
[MFA Supabase](https://supabase.com/docs/guides/auth/auth-mfa),
[checklist de produção](https://supabase.com/docs/guides/deployment/going-into-prod).
