# Testar os painéis

## Acessos locais

Abrir .tools/acessos.local.txt no editor para obter os três acessos de teste. O arquivo não é servido pelo Vite nem incluído no Git/bundle. Usar contas diferentes em janelas/perfis separados ou sair antes de trocar de papel.

## Cliente

1. Abrir /cadastro e criar uma conta com nome, e-mail e senha de pelo menos dez caracteres. Telefone é opcional; não é solicitado CPF.
2. Conferir /perfil, editar dados e sair/entrar novamente.
3. Abrir um espaço aprovado, selecionar serviço, profissional, data e horário. Conferir valor, duração, fuso e regra de cancelamento antes de confirmar.
4. Conferir /agendamentos, filtrar datas, remarcar e cancelar. Repetir cancelamento não deve duplicar operação. Horários ocupados devem deixar de aparecer para outros clientes.
5. Usar /recuperar-acesso e abrir a mensagem capturada em http://127.0.0.1:55435. A URL retorna para /redefinir-senha. Nenhuma mensagem sai para serviços externos neste ambiente.

## Proprietário do espaço

1. Entrar com a conta responsável e abrir /painel.
2. Conferir indicadores, agenda e ausência de valores inventados.
3. Criar/editar/inativar serviço; cadastrar profissional, vincular serviços e cadastrar expediente semanal.
4. Criar bloqueio livre; tentar bloquear sobre uma reserva e conferir o erro. Remover bloqueio pela agenda.
5. Atualizar perfil, fuso e antecedência para cancelamento. Mudanças em expediente não cancelam reservas já feitas.
6. Adicionar acesso por e-mail de uma conta existente. Gestor edita operação; Consulta apenas lê. Somente proprietário ou administração altera membros. O formulário não altera proprietário.
7. Criar um novo espaço em /cadastrar-espaco: fica pendente e não aparece publicamente antes da aprovação.

## Administração Zelupia

1. Abrir /admin com o acesso administrativo.
2. Filtrar período dos indicadores/gráfico; conferir clientes, espaços e volume de serviços, sem confundir com pagamentos.
3. Aprovar um espaço pendente, abrir sua gestão e verificar publicação. Suspender deve retirar do catálogo sem apagar histórico.
4. Consultar clientes com busca e exportar a página visível em CSV. Exportação não promete conter páginas não carregadas.
5. Criar/editar/inativar categorias e conferir a atividade administrativa.
6. Tentar /admin com conta cliente e verificar bloqueio. A autorização real também existe nas RPCs/RLS, independentemente dos botões.

## Acessibilidade e visual

Testar em 360/390 px e desktop. Conferir Tab, Shift+Tab, foco visível, labels, mensagens e navegação do menu móvel; Escape fecha o menu. Observar estados de carregamento, vazio, erro e sucesso. Respeitar prefers-reduced-motion.

`npm run test:e2e` cobre login real, perfil privado, recarga, saída no celular e regras
locais de rotas/cabeçalhos do build. As suítes de API cobrem isolamento, MFA, uploads,
concorrência e gestão. Continue a conferência manual de aparência, teclado, formulários
administrativos, reserva/remarcação no navegador e fluxos de e-mail no domínio hospedado.

## Limites explícitos

PIX e assinaturas usam confirmação manual; não há gateway, webhook ou conciliação
bancária automática. Upload de fotos e abertura de conversa externa pelo WhatsApp
estão implementados; não há chat próprio, SMS, avaliações ou implantação hospedada.
Dados de exemplo são exclusivos do seed de desenvolvimento e não devem ser levados
para produção. Seletores administrativos carregam até 100 categorias, espaços,
serviços ou profissionais; tabelas principais têm paginação. Antes de aumentar esse
volume, adicione busca paginada aos seletores.

A aprovação de conta por e-mail está desabilitada apenas no Auth local; todas as mensagens de teste vão ao Mailpit. Produção exigirá configuração própria de SMTP, URLs, confirmação de e-mail e demais controles no planejamento de hospedagem. Credenciais de teste não devem ser migradas.
