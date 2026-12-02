# Zelupia

Marketplace de descoberta e agendamento de cuidados, com React, TypeScript strict, Vite, Tailwind e Supabase/PostgreSQL, com desenvolvimento local e configuração de produção para Vercel.

## Executar

```sh
npm ci
npm run db:start
npm run db:env
npm run dev
```

- Aplicação: http://127.0.0.1:5173
- Administração Zelupia: http://127.0.0.1:5173/admin
- Painel do espaço: http://127.0.0.1:5173/painel
- Cadastro do cliente: http://127.0.0.1:5173/cadastro
- Minha conta: http://127.0.0.1:5173/perfil
- Meus agendamentos: http://127.0.0.1:5173/agendamentos
- Studio: http://127.0.0.1:55434
- E-mails de teste: http://127.0.0.1:55435

Docker e a CLI Supabase fixada no projeto executam em Linux/macOS ou WSL2 (Windows). As portas permanecem vinculadas a 127.0.0.1. O wrapper db:start mantém o WSL ativo sem janela adicional; db:stop preserva os volumes. Nenhum serviço hospedado foi vinculado, nenhum deploy ou push foi feito.

## Acessos para teste

Três contas reais do Auth local foram preparadas: administração, responsável pela Barbearia Estilo e cliente. E-mails e senhas geradas estão **somente em .tools/acessos.local.txt**, ignorado pelo Git e bloqueado por HTTP no Vite. Não usar essas contas em produção. A administração exige cadastrar MFA antes de acessar dados administrativos. A configuração pode ser repetida sem trocar senhas existentes:

```sh
npm run db:accounts
```

Também é possível criar uma conta sua pela interface. Para conceder administração a essa conta local, execute no terminal confiável:

```sh
npm run superadmin -- definir seu-email
```

### Super Admin (dono da plataforma)

```
npm run superadmin -- definir voce@email.com --senha "SuaSenhaForte" --nome "Seu Nome"
npm run superadmin -- listar
npm run superadmin -- remover voce@email.com
npm run superadmin            # reaplica os Super Admins salvos (ex.: depois de recriar o banco)
```

`definir` cria a conta se ainda não existir (já confirmada; sem `--senha`, gera uma e mostra uma única vez) e concede acesso total. Conta existente mantém a senha. Os e-mails ficam em `.tools/superadmin.local.json` (ignorado pelo Git).

O navegador não pode conceder administração da plataforma a si mesmo. Proprietários e gestores de espaços são definidos por vínculo com cada estabelecimento; um cliente pode também ter um ou mais espaços.

## Funcionalidades

**Cliente:** cadastro, entrada/saída, recuperação de senha pelo e-mail local, edição de nome/telefone, catálogo, busca, cidades e categorias do banco, escolha de serviço/profissional/data/horário, reserva, histórico, cancelamento e remarcação.

**Espaço:** cadastro sujeito à aprovação, indicadores reais, agenda filtrada/paginada, serviços com preço/duração/intervalo, profissionais e vínculos de serviços, expediente semanal, bloqueios, perfil público, política de cancelamento e acessos de gestores/consulta.

**Zelupia:** indicadores e gráfico por período, espaços com revisão/aprovação/suspensão, acesso operacional a cada espaço, clientes com busca/exportação da página, agenda global, categorias e atividade administrativa.

Indicadores são calculados no banco, inclusive quando o resultado é zero. Volume de serviços agendados/concluídos não representa pagamentos recebidos. Não há pagamento online. O catálogo inclui exemplos claramente identificados; novos dados são persistidos no PostgreSQL.

Regras: intervalo entre atendimentos conta como tempo ocupado; antecedência mínima de 15 minutos; agenda pública dos próximos 60 dias; cancelamento/remarcação com antecedência padrão de 120 minutos, configurável por espaço. Datas respeitam o fuso IANA do estabelecimento. Serviço inativo ou publicação suspensa não aceita novas reservas. Conclusão de atendimento exige gestor e término já ocorrido. Histórico é preservado; inativação substitui exclusão destrutiva.

## Banco e SQL

```sh
npm run db:status
npm run db:migrate
npm run db:seed
npm run db:types
npm run db:export
npm run db:stop
```

- supabase/migrations: alterações versionadas; não editar migrations já aplicadas.
- database/zelupia.sql: estrutura consolidada.
- database/zelupia-completo.sql: estrutura + exemplos fictícios, para desenvolvimento NOVO.
- database/seed.sql: exemplos separados; reexecução não sobrescreve registros existentes.
- src/types/database.ts: tipos gerados do PostgreSQL.

Os SQLs exigem a infraestrutura Supabase Auth/roles, não são instaladores do Supabase em PostgreSQL puro. Não reaplicar consolidado em banco já inicializado. Nenhuma senha, conta de teste ou dado privado integra o SQL exportado. Nunca usar db reset/prune/remoção de volumes para reiniciar o ambiente.

## Verificar

```sh
npm run lint
npm run typecheck
npm test
npm run db:test
npm run db:smoke
npm run db:test:flows
npm run db:test:auth
npm run build
```

A suíte SQL usa fixtures próprias e rollback; as suítes de API usam contas descartáveis e removem somente o que criaram. Testes de autorização usam JWTs reais, sem service_role nas asserções. Testes de agenda disputam horários em paralelo.

O GitHub Actions em .github/workflows/ci.yml valida frontend, banco descartável, concorrência, MFA, recuperação, restauração de backup e navegador; também confere se database/ está em dia com as migrations. Use npm run format para formatar o código com Prettier.

Perfis são criados no banco pelo trigger on_auth_user_created (migration 20261120120000) a partir dos metadados do cadastro.

Roteiro manual e limites desta entrega: docs/dashboard-testing.md. Modelo e segurança: docs/database.md e docs/architecture.md. Preparação de produção, variáveis públicas e procedimento de publicação: docs/deployment.md. A publicação depende de configuração real de domínio, dados legais, Auth/SMTP, backup e homologação.

## Produção

Use `.env.production.example` para configurar os campos públicos reais e execute
`npm run build:production`. Esse comando recusa configuração local, dados legais
incompletos e segredos no frontend. A Vercel utiliza esse comando automaticamente
pela configuração versionada. `npm run build` é o build para verificação local.

```sh
npm run db:check
npm run db:test:restore
npm run build
npx --no-install playwright install chromium
npm run test:e2e
```

Não há deploy ou migração remota automática. Procedimento completo e pendências
operacionais em [docs/deployment.md](docs/deployment.md).
