# Banco local da Zelupia

## Instalação executada

Windows com Ubuntu-24.04/WSL2 já existente. Instalados Docker Engine 29.10.0 (repositório oficial Docker), ferramentas de containers e Supabase CLI Linux 3.2.0 (release oficial, SHA-256 verificado). Docker permanece restrito ao socket Unix do WSL; não foi aberta API TCP do Docker nem concedido acesso adicional a usuários.

PostgreSQL 17 é fornecido pela stack Supabase no container supabase_db_zelupia. O nome do banco é postgres, padrão da stack; o isolamento da aplicação é feito pelo projeto/container/volume zelupia. Supabase Auth, REST, gateway, Studio e caixa de e-mail local estão ativos. Storage, Realtime, Functions, analytics e pooler não foram habilitados. XAMPP/MariaDB preservados.

A rede Docker zelupia-local publica portas apenas em 127.0.0.1. Após iniciar, npm run db:status mostra saúde e bindings sem imprimir chaves administrativas.

## Reiniciar e acessar

Na raiz do projeto, npm run db:start; depois npm run db:env para atualizar .env.local somente com URL/chave pública locais, e npm run dev. Reinicie Vite após atualizar .env.local. O Windows acessa localhost encaminhado pelo WSL; o primeiro acesso pode levar alguns segundos após a inicialização.

Studio: http://127.0.0.1:54323. PostgreSQL: 127.0.0.1:54322, banco postgres. O CLI administra a configuração local; não copiar credenciais de desenvolvimento para produção.

npm run db:stop preserva volumes. Não usar --no-backup, reset, prune ou remoção de volumes como forma de reiniciar. O script não altera execution policy persistente do Windows; usa Bypass somente no processo que executa o wrapper local versionado.

## Modelo

| Tabela | Finalidade e acesso |
|---|---|
| profiles | Nome e telefone privados; somente o próprio usuário |
| categories | Categorias extensíveis; leitura pública das ativas |
| establishments | Perfil público de espaços publicados; edição por gestor do próprio espaço |
| establishment_members | Permissões owner/manager/viewer por estabelecimento; usuário lê apenas seu vínculo e não pode se promover |
| professionals | Profissionais públicos ativos; login não é obrigatório |
| services | Serviços ativos, duração, intervalo e preço em centavos |
| professional_services | Relações profissional/serviço, com chaves compostas impedindo cruzamento entre estabelecimentos |
| weekly_availability | Expediente semanal em minutos locais; somente membros leem |
| calendar_entries | Reservas e bloqueios privados; leitura por cliente dono ou membro autorizado do espaço |

Todas as nove tabelas públicas têm RLS e grants explícitos. Ausência de grant/política de escrita nega a operação. Não há SECURITY DEFINER nem autorização baseada em user_metadata. Vínculos de membros e manutenção administrativa de serviços/profissionais permanecem restritos ao administrador do banco nesta entrega; serão expostos por fluxos autorizados nas próximas etapas.

A agenda usa timestamptz, snapshots de serviço/preço/duração e chave de idempotência por cliente. Reservas e bloqueios compartilham a constraint de exclusão calendar_no_overlap, com intervalos [início,fim), permitindo horários consecutivos. A duração final inclui intervalo. Toda escrita de agenda pelo cliente foi negada até existir RPC transacional que valide horário, expediente, fuso, serviço/profissional, preço, idempotência e transições de estado. A constraint já existe, mas esta entrega não representa fluxo completo de reserva/remarcação/cancelamento.

Fuso de exemplo: America/Fortaleza, validado no PostgreSQL. O fuso não depende do navegador. Valores são inteiros em centavos. Não há tabela de avaliações nesta etapa.

## Reproduzir em outro computador

Instalar WSL/Ubuntu e Node compatível. Revisar e executar scripts/install-local-runtime.sh no Ubuntu com autorização para instalação; o script usa apt oficial e valida o checksum do CLI. Não executa remoção de bancos existentes. Depois executar os comandos do README no PowerShell. Linux pode executar bash scripts/local-runtime.sh start diretamente na raiz.

A primeira inicialização de uma stack nova aplica as migrations e o seed. Em stack existente, usar npm run db:migrate e npm run db:seed; o seed é determinístico, usa ON CONFLICT DO NOTHING e não sobrescreve registros existentes.

supabase/migrations é a fonte da estrutura. Criar novas migrations com npx --no-install supabase migration new nome, revisar, aplicar localmente e regenerar os tipos. Não modificar uma migration já aplicada; criar uma nova.

npm run db:export gera database/zelupia.sql e database/seed.sql sem chaves nem usuários. O consolidado é para um banco Supabase NOVO e exige infraestrutura auth/roles já criada. Esse SQL não inclui dados futuros dos usuários: planejar exportação/backup separadamente antes de migrar. Jamais aplicar seed fictício em produção por acidente.

## Verificações

38 testes pgTAP em contextos anon/authenticated cobrem visibilidade, acesso cruzado de clientes e estabelecimentos, autoelevação, escrita direta, preço negativo, profissional/serviço de outro tenant, fuso inválido, sobreposição e horários consecutivos. Os testes SQL fazem rollback de todos os dados temporários.

O smoke test usa duas sessões reais do Supabase Auth e a chave pública; nenhum teste de RLS usa service_role. Limpeza administrativa se limita aos UUIDs/e-mails descartáveis criados pela própria execução. Testes completos de concorrência e RPC de reservas permanecem para a etapa de agendamento.

O exportador também gera database/zelupia-completo.sql, um único arquivo com estrutura e seed fictício. É exclusivo para ambiente de desenvolvimento novo.
