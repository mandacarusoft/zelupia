# Banco local

PostgreSQL 17.12 via Supabase CLI 3.2.0, Docker Engine 29.10.0 e Ubuntu-24.04/WSL2. Projeto/container/volume zelupia; nome padrão do banco: postgres. XAMPP/MariaDB preservados. Portas somente em 127.0.0.1. Comandos de início, parada, migrations, seed, testes, tipos e exportação no README.

## Modelo público (RLS)

| Tabela | Uso |
|---|---|
| profiles | Nome/telefone privados por usuário |
| categories | Categorias extensíveis, ordenação e ativação |
| establishments | Perfil público, publicação sujeita a aprovação, fuso e antecedência de cancelamento |
| establishment_members | Owner/manager/viewer por estabelecimento |
| professionals | Equipe pública ativa sem login obrigatório |
| services | Preço em centavos, duração e intervalo em minutos |
| professional_services | Relação profissional/serviço com FKs compostas por estabelecimento |
| weekly_availability | Períodos semanais em minutos locais, leitura por membro |
| calendar_entries | Reservas/bloqueios, snapshots, status, motivo e idempotência |

## Modelo privado

private.platform_admins: administração global da Zelupia. private.audit_log: ações operacionais. private.reschedule_requests: solicitações de remarcação idempotentes. Essas tabelas têm RLS e nenhum grant direto a clientes. Não são expostas na Data API.

RPCs públicas são SECURITY INVOKER; as implementações privilegiadas residem em private, com identidade/autorização explícitas, search_path vazio e EXECUTE restrito. A justificativa e o fluxo estão em architecture.md. Não há SECURITY DEFINER público nem autorização por metadados editáveis.

## Regras

- Espaço novo fica pendente; só administração publica/suspende. Suspensão não apaga histórico.
- Proprietário/gestor edita serviços, profissionais, horários e perfil do seu espaço; consulta apenas lê. Só proprietário/admin gerencia membros. O formulário não altera proprietário.
- Slots são públicos apenas para serviços/profissionais ativos de espaço publicado/aprovado. Retornam somente starts_at/ends_at. Nunca retornar registros de clientes para calcular ocupação.
- Horizonte de 60 dias, passo de 15 minutos e antecedência mínima de 15 minutos para reserva.
- Ocupação inclui duração + intervalo. Timestamps usam timestamptz e o expediente é calculado no fuso IANA do espaço.
- Constraint calendar_no_overlap protege reservas e bloqueios simultâneos. O lock por profissional serializa alterações relacionadas.
- Snapshots de preço/duração são calculados no banco. Divergência com a confirmação apresentada exige atualizar a tela.
- Cancelamento/remarcação online respeitam antecedência configurável (padrão 120 minutos); gestor pode cancelar para resolver a operação. Concluir exige gestor e término no passado. Cliente não muda preço, dono ou status arbitrariamente.
- Profissional/serviço com histórico é inativado, não excluído. Vínculo usado por histórico não pode ser removido.

## Teste grátis e assinatura

- `private.platform_settings` (linha única): dias de teste, tolerância, plano, valor, período e dados do PIX.
- `private.space_billing`: situação de cada espaço (`trial`, `active`, `suspended`), fim do teste, pago até, último pagamento e observação interna. Criada automaticamente por trigger ao cadastrar um espaço.
- `private.billing_state(espaço)` calcula a situação (`trial`, `trial_ending`, `trial_expired`, `active`, `due_soon`, `overdue`, `expired`, `suspended`) e se o espaço está bloqueado.
- Espaço bloqueado: fora do catálogo (política `establishments_public_read`), sem horários (`public_slots`) nem reservas (`book_checked`), e escrita do painel recusada em `can_access(..., true)`. A administração continua podendo editar.
- RPCs: `trial_offer`, `space_billing` (membros do espaço) e `admin_platform_settings`, `admin_save_platform_settings`, `admin_billing_list`, `admin_set_billing` (administração).

## SQL e reproducibilidade

Migrations versionadas em supabase/migrations; tipos gerados por npm run db:types. Não alterar migrations já aplicadas: criar outra com o CLI. Seed determinístico sem contas ou senhas, ON CONFLICT DO NOTHING e exemplos aprovados explicitamente. Não sobrescreve dados existentes.

npm run db:export gera estrutura e exemplos separados, além de database/zelupia-completo.sql para um ambiente de desenvolvimento NOVO. Os arquivos exigem a infraestrutura real do Supabase (Auth, roles, extensões). Não reaplicar consolidado sobre banco inicializado. O consolidado foi restaurado em banco temporário separado com infraestrutura de schema do Supabase real e sem dados de usuários; estrutura/RPCs/seed verificados.

Parar preserva volumes. Não executar reset, prune ou remover volumes para reiniciar. Usuários, arquivos e dados privados futuros precisam de backup/migração separados, pois não integram o exportador de schema/seed.

## Verificação

38 testes SQL criam fixtures próprias numa transação e fazem rollback. API usa JWTs reais para testar limites de cliente, proprietário, consulta e administrador, incluindo acesso cruzado, mutações, reservas simultâneas, duplo clique, remarcações e bloqueios concorrentes. Recuperação de senha usa só Mailpit local e conta descartável. Nenhum teste de autorização usa service_role nas asserções. Provisionamento e limpeza administrativa dos testes são separados das asserções.
