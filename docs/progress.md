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
