# Decisões

## Base

React/Vite/TypeScript strict/Tailwind, interface mobile-first e identidade violeta/menta da Zelupia. Logo fornecida preservada; imagens de espaços são ilustrativas locais. Um único projeto, sem servidor Express ou serviços hospedados.

## Contas e operação

Supabase Auth real para cadastro, login, sessão, logout e recuperação. Perfil privado por usuário; a mesma conta pode ser cliente e membro de espaços. Papéis de negócio por vínculo, sem role global em profiles e sem confiar em user_metadata para autorizar.

Administração da Zelupia em tabela privada, provisionada por procedimento confiável local. O usuário não pode selecionar administração no cadastro. Três contas locais para teste têm senhas geradas e guardadas fora do código público. Arquivos de credenciais são ignorados e negados pelo Vite.

Espaços novos passam por aprovação. A administração acompanha métricas reais, cadastros, agenda e atividade. Gestão do espaço organiza equipe, catálogo, horários, bloqueios e acessos. Dados vazios permanecem vazios, sem avaliações, faturamento ou atendimentos inventados.

## Reservas

Implementada agenda real para os painéis refletirem a operação. Reservas e bloqueios no mesmo ledger temporal; FKs compostas evitam cruzamento de espaços. RPCs privadas privilegiadas são necessárias para validar e escrever atomicamente sem liberar escrita direta. Wrappers públicos são invoker. Auth/autorização, search_path e EXECUTE são controlados. Auditoria não registra payloads sensíveis.

Preço/duração finais vêm do banco; comparação com valores apresentados protege a confirmação. Cancelamento e remarcação têm antecedência configurável, padrão de duas horas. Sem pagamento online: valores nos indicadores representam volume de serviços, não dinheiro recebido pela plataforma.

## Etapa seguinte

Aguardar teste desta entrega antes de planejar hospedagem. Não houve deploy, vínculo remoto, push ou preparação de contas de produção. SMTP/confirmacão de e-mail, domínio, ambientes, backups e observabilidade serão tratados no planejamento posterior.
