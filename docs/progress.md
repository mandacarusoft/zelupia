# Progresso

## Base e banco local

React/TypeScript strict/Vite/Tailwind, identidade visual, catálogo e Supabase/PostgreSQL 17 locais via Docker/WSL. Dados de exemplo identificados. Sem publicação, push ou conexão com serviços hospedados.

## Etapa: contas e dashboards

Entregues três áreas reais: administração Zelupia, gestão do espaço e cliente. Cadastro/login/saída/recuperação de senha e perfil; indicadores calculados no banco, gráfico por período, listas paginadas, aprovação/suspensão, gestão de categorias, clientes e atividade. Espaços gerenciam serviços, profissionais/vínculos, expediente, bloqueios, perfil e acessos. Cliente consulta horários livres e cria/remarca/cancela reservas.

Migrations adicionais versionam administração privada, auditoria, publicação aprovada, RPCs transacionais e verificação de preço/duração na confirmação. RLS segue em todas as tabelas públicas. Nenhuma escrita direta na agenda ou promoção administrativa no navegador.

Validação executada: 38 verificações SQL; fluxo de API com sessões reais, isolamento de contas/empresas, gestão, aprovação, reservas simultâneas, idempotência, remarcações concorrentes e bloqueios concorrentes; recuperação de senha por e-mail local, troca e novo login; restauração do SQL consolidado em banco temporário; lint/typecheck/Vitest/build e analisadores SQL/segurança sem problemas.

Três acessos exclusivamente locais estão em .tools/acessos.local.txt, ignorados pelo Git e bloqueados por HTTP. Os testes descartáveis limpam somente seus próprios registros.

Limite de verificação visual: leitura acessível do cadastro no Chrome realizada, mas captura de imagem/host DOM indisponíveis. Seguir docs/dashboard-testing.md para testar os painéis visualmente.

Próxima etapa, após o teste do usuário: planejamento de hospedagem, custos, ambientes, domínio, autenticação/SMTP, backup, observabilidade e implantação. Não executada nesta entrega.

## Etapa: teste grátis (demo) e assinatura por PIX

Todo espaço novo começa com teste grátis (padrão 7 dias, configurável). Durante o teste, o painel mostra quantos dias faltam; nos últimos 3 dias o aviso vira alerta com o PIX. Quando o teste ou a assinatura vencem (após a tolerância), ou a administração suspende o espaço: ele sai do catálogo, não recebe novos agendamentos e o painel fica só para consulta, com a página **Assinatura** mostrando QR Code e PIX copia e cola (BR Code com valor e identificador do espaço). Agendamentos já marcados e dados cadastrados são preservados.

Administração → **Assinaturas**: configura dias de teste, tolerância, plano, valor, período e chave PIX (CPF, CNPJ, e-mail, celular ou aleatória), com prévia do que o empreendedor vê; lista os espaços por situação e permite registrar pagamento (soma um período ou define a data), estender o teste, suspender, reativar e liberar sem vencimento. Tudo auditado.

Banco: migration `20261128120000_trial_billing.sql` (dados de cobrança em `private`, bloqueio aplicado no catálogo, nos horários, na reserva e em toda escrita do painel via `can_access`). Espaços existentes e de exemplo ficam ativos sem vencimento. 16 novas verificações em `supabase/tests/database.test.sql`.

## Etapa: perfis Dono e Funcionário

Perfis do espaço reduzidos a **Dono** (painel completo) e **Funcionário** (só a própria visão geral, agenda e horários, sem editar). Gestor virou Dono e Consulta virou Funcionário na migration `20261128150000_team_roles.sql`.

O dono libera o acesso em Profissionais → "Acesso ao sistema": se o e-mail já tem conta, ela é ligada; se não, o dono define uma senha provisória e a conta é criada já confirmada. No primeiro login a pessoa cria a própria senha e aceita os termos (`/primeiro-acesso`). Dono que também atende liga o próprio e-mail ao seu cadastro de profissional e ganha "Minha agenda" e "Meus horários". Tirar o acesso mantém a conta como cliente.

A conta é criada por função SQL protegida (`give_professional_access`), sem Edge Function, porque o edge runtime está desligado no ambiente local. O vínculo conta ↔ profissional fica em `private.professional_accounts`. A agenda (RLS e `list_appointments`) e os indicadores mostram ao funcionário apenas os atendimentos dele; assinatura e equipe são só do dono. Agenda mostra telefone e botão de WhatsApp do cliente. 21 novas verificações SQL.

## Etapa: PIX do espaço, foto de perfil e ajustes de navegação

- Cada espaço tem a própria cobrança pelo PIX (menu **Cobrança**): chave, favorecido, cidade, WhatsApp para comprovantes e percentual pago ao agendar (50 = metade agora; 0 = sem divisão, cobra 100%). Ao agendar, o cliente vê o QR Code com o valor, "Já paguei" e "Enviar comprovante" (WhatsApp do espaço). O horário fica "Aguardando pagamento" até o dono marcar como pago na Agenda (filtro "Pagamento pendente" e botão Atualizar). Migration `20261128170000_avatars_and_space_payments.sql`.
- Foto de perfil da conta (bucket `avatars`, WebP 256×256), separada da foto de profissional; no painel, o funcionário aparece com a foto de Profissionais.
- Página Buscar própria, grade de horários alinhada e menu "Sou um espaço"/"Meu trabalho" só para quem tem espaço ou equipe.

## Etapa: segurança de sessão

Saída automática por inatividade (30 min cliente/Super Admin, 2 h dono/funcionário) com aviso; "Manter conectado" no login; "Sair de todos os aparelhos" e desconexão dos outros aparelhos ao trocar a senha; confirmação de senha (ou código) para PIX, equipe e assinaturas, validada no banco pelo claim `amr`; senha forte para senhas novas; verificação em duas etapas por app autenticador (obrigatória para o Super Admin; quem ativa só acessa painéis em nível aal2); limite de sessão no servidor (30 dias / 8 h sem uso) e cabeçalhos de produção. Migration `20261129100000_session_security.sql`.

Sessão termina ao fechar o navegador; 5 senhas erradas bloqueiam a conta por 2 minutos (hook do Auth, migration `20261129110000_login_lockout.sql`) e limite de 15 logins por IP a cada 5 minutos.

## 2026-11-30 — preparação de produção

Branch `fix/production-readiness`, baseada em `develop`. Nova migration obriga fator
MFA verificado e token aal2 no banco para operações administrativas; a descoberta do
próprio papel permanece disponível para permitir o cadastro do autenticador.

Configuração Vercel versionada com headers, cache e fallback que preserva arquivos e
/api. Build de publicação exige configuração HTTPS, chave pública e dados legais reais.
Scripts de banco/teste funcionam em Linux sem depender de powershell.exe; CLI e
Playwright fixados, tipos gerados novamente do banco e CI com banco descartável.

Verificados em stack isolada, sem alterar o banco original: todas as migrations,
181 asserções SQL, cadastro/perfis/RLS, MFA TOTP real, uploads, autorização por espaço,
concorrência de reservas/remarcações/bloqueios, recuperação por e-mail e restauração
completa de dump PostgreSQL em banco descartável. Os 44 testes Vitest e 5 testes do
validador passaram, assim como lint e formatação. Dois testes Playwright verificaram
login/perfil/recarga/saída no celular e regras locais de rotas/headers/cache. Schema
oficial da Vercel aceitou vercel.json; Security Advisors sem alertas e npm audit de
produção sem vulnerabilidades conhecidas. A stack de verificação foi parada,
preservando volumes; o banco original permaneceu nas quatro migrations anteriores.

A publicação continua dependente dos dados reais de domínio/empresa/privacidade,
projeto Supabase hospedado com Auth/SMTP configurados, backups e acompanhamento
operacional. O validador recusa a configuração local atual, como esperado. Nenhum
projeto remoto foi vinculado e não houve deploy ou push. Consulte docs/deployment.md.
