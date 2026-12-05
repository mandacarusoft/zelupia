begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select no_plan();
-- Token de teste com senha confirmada agora (claim amr), como logo após o login.
select set_config('request.jwt.claims', json_build_object('amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now())::bigint)))::text, true);
-- Fixtures próprias da suíte: não dependem nem alteram os dados do usuário.
insert into public.categories(id,name) values ('rls-barbearia','Barbearia'),('rls-unhas','Unhas'),('rls-cabelo','Cabelo'),('rls-sobrancelhas','Sobrancelhas');
insert into public.establishments(id,slug,name,category_id,city,neighborhood,description,published,review_status) values
('e1000000-0000-4000-8000-000000000001','rls-barbearia-estilo','Barbearia Estilo','rls-barbearia','Cidade Teste RLS','Centro','Corte e barba',true,'approved'),
('e1000000-0000-4000-8000-000000000002','rls-studio-bella','Studio Bella','rls-unhas','Cidade Teste RLS','Centro','Manicure e pedicure',true,'approved'),
('e1000000-0000-4000-8000-000000000003','rls-espaco-essencia','Espaço Essência','rls-cabelo','Cidade Teste RLS','Centro','Corte feminino',true,'approved'),
('e1000000-0000-4000-8000-000000000004','rls-olhar-studio','Olhar Studio','rls-sobrancelhas','Cidade Teste RLS','Centro','Design',true,'approved');
insert into public.professionals(id,establishment_id,display_name)
select ('e2000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid,('e1000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid,'Profissional RLS' from generate_series(1,4) n;
insert into public.services(id,establishment_id,category_id,name,price_cents,duration_minutes) values
('e3000000-0000-4000-8000-000000000001','e1000000-0000-4000-8000-000000000001','rls-barbearia','Corte',3000,30),
('e3000000-0000-4000-8000-000000000003','e1000000-0000-4000-8000-000000000002','rls-unhas','Manicure e pedicure',2500,40),
('e3000000-0000-4000-8000-000000000005','e1000000-0000-4000-8000-000000000003','rls-cabelo','Corte feminino',4500,60),
('e3000000-0000-4000-8000-000000000007','e1000000-0000-4000-8000-000000000004','rls-sobrancelhas','Design',2000,30);
insert into public.professional_services(professional_id,service_id,establishment_id) select p.id,s.id,s.establishment_id from public.professionals p join public.services s on s.establishment_id=p.establishment_id where p.id::text like 'e2000000-%';

-- Identidades fictícias apenas para esta transação; asserções de acesso usam roles
-- anon/authenticated e sub reais de auth.users, nunca service_role.
insert into auth.users (id, email) values
('a0000000-0000-4000-8000-000000000001','client-a@example.invalid'),
('a0000000-0000-4000-8000-000000000002','client-b@example.invalid'),
('a0000000-0000-4000-8000-000000000003','owner-a@example.invalid'),
('a0000000-0000-4000-8000-000000000004','owner-b@example.invalid'),
('a0000000-0000-4000-8000-000000000005','viewer@example.invalid');
-- O trigger on_auth_user_created cria um perfil para cada usuário inserido.
select is((select count(*) from public.profiles where id::text like 'a0000000-%'),5::bigint,'Trigger cria perfil ao cadastrar usuário');
select is((select display_name from public.profiles where id='a0000000-0000-4000-8000-000000000001'),'client-a','Perfil sem nome usa o início do e-mail');
insert into auth.users (id, email, raw_user_meta_data) values
('a0000000-0000-4000-8000-000000000009','meta@example.invalid','{"display_name":"  Nome Meta  ","phone":"123","terms_version":"2026-11-20"}');
select is((select count(*) from private.legal_acceptances where user_id='a0000000-0000-4000-8000-000000000009' and version='2026-11-20' and context='signup'),2::bigint,'Cadastro registra aceite dos termos e da privacidade');
select is((select count(*) from private.legal_acceptances where user_id='a0000000-0000-4000-8000-000000000001'),0::bigint,'Sem aceite nos metadados, nada é registrado');
select is((select display_name from public.profiles where id='a0000000-0000-4000-8000-000000000009'),'Nome Meta','Trigger usa display_name dos metadados');
select is((select phone from public.profiles where id='a0000000-0000-4000-8000-000000000009'),null,'Telefone inválido nos metadados é descartado');
-- Mantém o cenário original: apenas os clientes A e B possuem perfil.
delete from public.profiles where id in ('a0000000-0000-4000-8000-000000000003','a0000000-0000-4000-8000-000000000004','a0000000-0000-4000-8000-000000000005','a0000000-0000-4000-8000-000000000009');
update public.profiles set display_name = case id when 'a0000000-0000-4000-8000-000000000001' then 'Cliente A' else 'Cliente B' end
where id in ('a0000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000002');
insert into public.establishment_members (establishment_id,user_id,permission) values
('e1000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000003','owner'),
('e1000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000004','owner'),
('e1000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000005','staff');
insert into public.establishments (id,slug,name,category_id,city,neighborhood,published)
values ('90000000-0000-4000-8000-000000000001','teste-rascunho','Rascunho privado','rls-cabelo','Cidade Teste RLS','Centro',false);
insert into public.calendar_entries (id,establishment_id,professional_id,kind,customer_id,service_id,starts_at,ends_at,service_name_snapshot,price_cents_snapshot,duration_minutes_snapshot,buffer_minutes_snapshot,idempotency_key) values
('b0000000-0000-4000-8000-000000000001','e1000000-0000-4000-8000-000000000001','e2000000-0000-4000-8000-000000000001','appointment','a0000000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001','2030-01-02 12:00:00+00','2030-01-02 12:30:00+00','Corte',3000,30,0,'c0000000-0000-4000-8000-000000000001'),
('b0000000-0000-4000-8000-000000000002','e1000000-0000-4000-8000-000000000002','e2000000-0000-4000-8000-000000000002','appointment','a0000000-0000-4000-8000-000000000002','e3000000-0000-4000-8000-000000000003','2030-01-02 12:00:00+00','2030-01-02 12:40:00+00','Manicure',2500,40,0,'c0000000-0000-4000-8000-000000000002');

select ok((select bool_and(c.relrowsecurity) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r'), 'Todas as tabelas públicas têm RLS');
select ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prosecdef), 'Nenhuma função pública SECURITY DEFINER');

set local role anon;
select is((select count(*) from public.establishments where slug='teste-rascunho'),0::bigint,'Anônimo não vê rascunho');
select is((select count(*) from public.search_catalog('Cidade Teste RLS')),4::bigint,'Catálogo público vem do banco');
select is((select count(*) from public.search_catalog('Cidade Teste RLS','ESSENCIA')),1::bigint,'Busca SQL ignora acentos');
select is((select count(*) from public.search_catalog('Cidade Teste RLS','pedicure','rls-unhas')),1::bigint,'Busca SQL combina serviço e categoria');
select is((select count(*) from public.search_catalog('Icó')),0::bigint,'Filtro de cidade SQL');
select is((select slug from public.search_catalog('Cidade Teste RLS','','','price',1)), 'rls-olhar-studio','Ordenação de preço no servidor');
select is((select count(*) from public.search_catalog('Cidade Teste RLS','','','name',2)),2::bigint,'Paginação respeita limite');
select throws_ok('select * from public.profiles','42501',null,'Anônimo não acessa perfis');
select throws_ok('select * from public.calendar_entries','42501',null,'Anônimo não acessa dados de reservas');
select throws_ok('select * from public.establishment_members','42501',null,'Anônimo não acessa membros');
select throws_ok($$insert into public.categories(id,name) values ('intruso','Intruso')$$,'42501',null,'Anônimo não escreve catálogo');
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select is((select count(*) from public.profiles),1::bigint,'Cliente vê somente seu perfil');
select is((select display_name from public.profiles),'Cliente A','Perfil corresponde ao usuário');
select lives_ok($$update public.profiles set display_name='Cliente A editado' where id=auth.uid()$$,'Cliente edita próprio nome');
with changed as (update public.profiles set display_name='Ataque' where id='a0000000-0000-4000-8000-000000000002' returning id) select is((select count(*) from changed),0::bigint,'Cliente não edita perfil alheio');
select throws_ok($$update public.profiles set id='a0000000-0000-4000-8000-000000000005' where id=auth.uid()$$,'42501',null,'Não pode trocar dono do perfil');
select throws_ok($$insert into public.profiles(id,display_name) values ('a0000000-0000-4000-8000-000000000005','Ataque')$$,'42501',null,'Não cria perfil para terceiro');
select is((select count(*) from public.calendar_entries),1::bigint,'Cliente vê somente sua reserva');
select is((select count(*) from public.establishment_members),0::bigint,'Cliente não vê membros');
select throws_ok($$insert into public.establishment_members values ('e1000000-0000-4000-8000-000000000001',auth.uid(),'owner',now())$$,'42501',null,'Autoelevação proibida');
select throws_ok($$update public.calendar_entries set price_cents_snapshot=1$$,'42501',null,'Cliente não altera preço nem estado de reserva');
select throws_ok($$delete from public.calendar_entries$$,'42501',null,'Cliente não contorna cancelamento por DELETE');
select throws_ok($$insert into public.calendar_entries default values$$,'42501',null,'Reserva direta bloqueada');

select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select is((select count(*) from public.establishment_members),1::bigint,'Membro vê somente sua associação');
select is((select count(*) from public.calendar_entries),1::bigint,'Membro vê somente agenda do seu estabelecimento');
select is((select count(*) from public.profiles),0::bigint,'Membro não vê perfis privados de clientes');
select lives_ok($$select public.save_space('e1000000-0000-4000-8000-000000000001','Barbearia Estilo','Edição autorizada','rls-barbearia','Cidade Teste RLS','Canaúna','America/Fortaleza',120)$$,'Gestor edita seu estabelecimento pela RPC auditada');
select throws_ok($$select public.save_space('e1000000-0000-4000-8000-000000000002','Ataque','Ataque cruzado','rls-unhas','Cidade Teste RLS','Centro','America/Fortaleza',120)$$,'42501',null,'Gestor não edita outro estabelecimento');
select throws_ok($$update public.establishment_members set permission='owner'$$,'42501',null,'Membro não altera permissões');
-- Expediente com intervalo: 09:00-12:00 e 13:00-18:00 na quarta-feira.
select lives_ok($$select public.save_day_hours('e2000000-0000-4000-8000-000000000001',3,540,720,780,1080)$$,'Gestor salva expediente com intervalo');
select results_eq($$select start_minute,end_minute from public.weekly_availability where professional_id='e2000000-0000-4000-8000-000000000001' and weekday=3 order by start_minute$$,
  $$values (540,720),(780,1080)$$,'Intervalo gera dois períodos');
select is((select count(*) from public.available_slots('e2000000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001',
  ((now() at time zone 'America/Fortaleza')::date + ((3 - extract(dow from (now() at time zone 'America/Fortaleza')::date)::integer + 7) % 7) + 7))
  s where (s.starts_at at time zone 'America/Fortaleza')::time >= '11:31' and (s.starts_at at time zone 'America/Fortaleza')::time < '13:00'),0::bigint,'Clientes não veem horários dentro do intervalo');
select is((select count(*) from public.available_slots('e2000000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001',
  ((now() at time zone 'America/Fortaleza')::date + ((3 - extract(dow from (now() at time zone 'America/Fortaleza')::date)::integer + 7) % 7) + 7))
  s where (s.starts_at at time zone 'America/Fortaleza')::time in ('09:00','11:30','13:00','17:30')),4::bigint,'Clientes veem horários antes e depois do intervalo');
select lives_ok($$select public.save_day_hours('e2000000-0000-4000-8000-000000000001',3,480,null,null,1020)$$,'Gestor salva expediente sem intervalo');
select results_eq($$select start_minute,end_minute from public.weekly_availability where professional_id='e2000000-0000-4000-8000-000000000001' and weekday=3$$,
  $$values (480,1020)$$,'Novo expediente substitui o anterior do mesmo dia');
select throws_ok($$select public.save_day_hours('e2000000-0000-4000-8000-000000000001',3,540,780,720,1080)$$,'22023',null,'Retorno antes da saída para o intervalo é rejeitado');
select throws_ok($$select public.save_day_hours('e2000000-0000-4000-8000-000000000001',3,540,720,null,1080)$$,'22023',null,'Intervalo incompleto é rejeitado');
select throws_ok($$select public.save_day_hours('e2000000-0000-4000-8000-000000000002',3,540,null,null,1080)$$,'42501',null,'Gestor não altera expediente de outro espaço');
-- Termos no cadastro de espaço e autorização de divulgação (cliente A, que tem perfil, cadastra um espaço).
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select throws_ok($$select public.create_space('Espaço Sem Aceite','rls-barbearia','Cidade Teste RLS','Centro','2000-01-01',false)$$,'22023',null,'Espaço exige aceite da versão vigente dos termos');
select throws_ok($$select private.create_space('Contorno','rls-barbearia','Cidade Teste RLS','Centro')$$,'42501',null,'Cadastro de espaço sem termos não pode ser chamado diretamente');
select lives_ok($$select public.create_space('Espaço Com Aceite','rls-barbearia','Cidade Teste RLS','Centro','2026-11-20',true)$$,'Espaço é criado com aceite dos termos');
select is(public.space_marketing_consent((select id from public.establishments where name='Espaço Com Aceite')),true,'Autorização de divulgação registrada');
select lives_ok($$select public.set_space_marketing_consent((select id from public.establishments where name='Espaço Com Aceite'),false)$$,'Gestor revoga a divulgação');
select is(public.space_marketing_consent((select id from public.establishments where name='Espaço Com Aceite')),false,'Revogação registrada');
select is((select accepted from public.my_legal_status()),true,'Aceite no cadastro do espaço vale para o usuário');
-- Fotos do espaço (capa e logo) no Storage.
select lives_ok(format($$insert into storage.objects(bucket_id,name,owner) values ('space-images',%L,auth.uid())$$,
  (select id from public.establishments where name='Espaço Com Aceite')||'/cover-11111111-1111-4111-8111-111111111111.webp'),'Gestor envia capa para a pasta do seu espaço');
select throws_ok($$insert into storage.objects(bucket_id,name,owner) values ('space-images','e1000000-0000-4000-8000-000000000002/cover-11111111-1111-4111-8111-111111111111.webp',auth.uid())$$,'42501',null,'Não envia foto para a pasta de outro espaço');
select throws_ok(format($$insert into storage.objects(bucket_id,name,owner) values ('space-images',%L,auth.uid())$$,
  (select id from public.establishments where name='Espaço Com Aceite')||'/script.svg'),'42501',null,'Nome ou tipo de arquivo fora do padrão é recusado');
select is(public.set_space_image((select id from public.establishments where name='Espaço Com Aceite'),'cover',
  (select id from public.establishments where name='Espaço Com Aceite')||'/cover-11111111-1111-4111-8111-111111111111.webp'),null,'Capa salva no espaço');
select is((select cover_path from public.establishments where name='Espaço Com Aceite'),
  (select id from public.establishments where name='Espaço Com Aceite')||'/cover-11111111-1111-4111-8111-111111111111.webp','Caminho da capa gravado');
select throws_ok(format('select public.set_space_image(%L,%L,%L)',(select id from public.establishments where name='Espaço Com Aceite'),'logo',
  (select id from public.establishments where name='Espaço Com Aceite')||'/logo-22222222-2222-4222-8222-222222222222.webp'),'22023',null,'Não salva imagem que não foi enviada');
select throws_ok(format('select public.set_space_image(%L,%L,%L)',(select id from public.establishments where name='Espaço Com Aceite'),'logo',
  (select id from public.establishments where name='Espaço Com Aceite')||'/cover-11111111-1111-4111-8111-111111111111.webp'),'22023',null,'Capa não pode ser usada como logo');
select throws_ok($$select public.set_space_image('e1000000-0000-4000-8000-000000000001','cover',null)$$,'42501',null,'Não altera fotos de outro espaço');
select is(public.set_space_image((select id from public.establishments where name='Espaço Com Aceite'),'cover',null),
  (select id from public.establishments where name='Espaço Com Aceite')||'/cover-11111111-1111-4111-8111-111111111111.webp','Remover capa devolve o arquivo antigo para exclusão');
select throws_ok($$select public.set_space_marketing_consent('e1000000-0000-4000-8000-000000000002',true)$$,'42501',null,'Gestor não altera divulgação de outro espaço');
select throws_ok('select * from private.legal_acceptances','42501',null,'Registros de aceite não são acessíveis pela API');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000005',true);
select throws_ok($$select public.save_day_hours('e2000000-0000-4000-8000-000000000001',3,540,null,null,1080)$$,'42501',null,'Viewer não altera expediente');
select is((select accepted from public.my_legal_status()),false,'Usuário sem aceite aparece como pendente');
select lives_ok($$select public.accept_legal_terms('2026-11-20')$$,'Usuário existente aceita a versão vigente');
select is((select accepted from public.my_legal_status()),true,'Aceite posterior registrado');
select throws_ok($$select public.accept_legal_terms('2000-01-01')$$,'22023',null,'Versão desatualizada dos termos é recusada');
select throws_ok($$select public.set_space_marketing_consent('e1000000-0000-4000-8000-000000000001',true)$$,'42501',null,'Viewer não altera divulgação');
select throws_ok($$select public.save_space('e1000000-0000-4000-8000-000000000001','Ataque','Ataque viewer','rls-barbearia','Cidade Teste RLS','Centro','America/Fortaleza',120)$$,'42501',null,'Viewer não edita estabelecimento');
reset role;

select throws_ok($$insert into public.calendar_entries(establishment_id,professional_id,kind,starts_at,ends_at) values ('e1000000-0000-4000-8000-000000000001','e2000000-0000-4000-8000-000000000001','block','2030-01-02 12:15+00','2030-01-02 13:00+00')$$,'23P01',null,'Bloqueio não pode sobrepor reserva');
select lives_ok($$insert into public.calendar_entries(establishment_id,professional_id,kind,starts_at,ends_at) values ('e1000000-0000-4000-8000-000000000001','e2000000-0000-4000-8000-000000000001','block','2030-01-02 12:30+00','2030-01-02 13:00+00')$$,'Horários consecutivos permitidos');
select throws_ok($$insert into public.calendar_entries(establishment_id,professional_id,kind,starts_at,ends_at) values ('e1000000-0000-4000-8000-000000000002','e2000000-0000-4000-8000-000000000001','block','2030-01-03 12:00+00','2030-01-03 13:00+00')$$,'23503',null,'Profissional não pode pertencer a outro estabelecimento');
select throws_ok($$insert into public.services(establishment_id,category_id,name,price_cents,duration_minutes) values ('e1000000-0000-4000-8000-000000000001','rls-barbearia','Preço inválido',-10,30)$$,'23514',null,'Preço negativo é rejeitado no banco');
select throws_ok($$update public.establishments set timezone='Fuso/Inexistente' where id='e1000000-0000-4000-8000-000000000001'$$,'23514',null,'Fuso inválido rejeitado');
select throws_ok($$insert into public.professional_services(professional_id,service_id,establishment_id) values ('e2000000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000003','e1000000-0000-4000-8000-000000000001')$$,'23503',null,'Serviço de outro estabelecimento é rejeitado');
-- Endereço com CEP e município do IBGE.
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select lives_ok($$select public.save_space_address('e1000000-0000-4000-8000-000000000001','60110-000','ce','Fortaleza','2304400','Aldeota','Av. Santos Dumont','100')$$,'Dono salva endereço com CEP e IBGE');
select is((select postal_code||'|'||state_code||'|'||city from public.establishments where id='e1000000-0000-4000-8000-000000000001'),'60110000|CE|Fortaleza','CEP normalizado e UF em maiúsculas');
select throws_ok($$select public.save_space_address('e1000000-0000-4000-8000-000000000001','60110000','CE','São Paulo','3550308','Centro','Rua A','1')$$,'22023',null,'Município de outra UF é recusado');
select throws_ok($$select public.save_space_address('e1000000-0000-4000-8000-000000000001','6011','CE','Fortaleza','2304400','Centro','Rua A','1')$$,'22023',null,'CEP incompleto é recusado');
select throws_ok($$select public.save_space_address('e1000000-0000-4000-8000-000000000002','60110000','CE','Fortaleza','2304400','Centro','Rua A','1')$$,'42501',null,'Não altera endereço de outro espaço');
reset role;

-- PIX do espaço com sinal: depende de liberação da administração.
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select is(public.space_payments_allowed('e1000000-0000-4000-8000-000000000001'),false,'PIX dos clientes começa desligado');
select throws_ok($$select public.save_space_payment_settings('e1000000-0000-4000-8000-000000000001',true,'email','pix@barbearia.invalid','Barbearia Estilo','Cidade',50,'','')$$,'42501',null,'Sem liberação o dono não configura o PIX');
select throws_ok($$select public.space_payment_settings('e1000000-0000-4000-8000-000000000001')$$,'42501',null,'Sem liberação o dono não abre a cobrança');
select throws_ok($$select public.admin_set_payments_allowed('e1000000-0000-4000-8000-000000000001',true)$$,'42501',null,'Dono não libera o próprio PIX');
reset role;
insert into private.platform_admins(user_id) values ('a0000000-0000-4000-8000-000000000005') on conflict do nothing;
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000005',true);
select is((select is_admin from public.my_access() limit 1),true,'Admin sem MFA descobre somente o próprio vínculo para ativar duas etapas');
select throws_ok($$select public.admin_customers()$$,'42501',null,'Admin sem fator MFA não acessa clientes pela API');
select throws_ok($$select public.audit_events()$$,'42501',null,'Admin sem fator MFA não acessa auditoria pela API');
select throws_ok($$select public.admin_set_billing('e1000000-0000-4000-8000-000000000001','suspend')$$,'42501',null,'Admin sem MFA não altera assinatura por RPC');
reset role;
insert into auth.mfa_factors(id,user_id,status,factor_type,created_at,updated_at) values ('c1000000-0000-4000-8000-000000000005','a0000000-0000-4000-8000-000000000005','verified','totp',now(),now());
set local role authenticated;
select throws_ok($$select public.admin_customers()$$,'42501',null,'Admin com fator cadastrado e token aal1 continua bloqueado');
select set_config('request.jwt.claims', json_build_object('aal','aal2','amr', json_build_array(json_build_object('method','totp','timestamp', extract(epoch from now())::bigint)))::text, true);
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000005',true);
select lives_ok($$select public.admin_set_payments_allowed('e1000000-0000-4000-8000-000000000001',true)$$,'Administração libera o PIX do espaço');
select is((select allowed from public.admin_payment_spaces('Barbearia Estilo') where id='e1000000-0000-4000-8000-000000000001'),true,'Lista da administração mostra o espaço liberado');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select is(public.space_payments_allowed('e1000000-0000-4000-8000-000000000001'),true,'Dono vê que o PIX foi liberado');
select throws_ok($$select public.save_space_payment_settings('e1000000-0000-4000-8000-000000000001',true,'cpf','123','Barbearia','Cidade',50,'88999998888','')$$,'22023',null,'Chave PIX do espaço é validada');
select lives_ok($$select public.save_space_payment_settings('e1000000-0000-4000-8000-000000000001',true,'email','pix@barbearia.invalid','Barbearia Estilo','Cidade',50,'(88) 99999-8888','Envie o comprovante')$$,'Dono configura PIX com sinal de 50%');
select is((public.space_payment_settings('e1000000-0000-4000-8000-000000000001'))->>'whatsapp','5588999998888','WhatsApp normalizado com DDI');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select is((public.booking_payment_info('e1000000-0000-4000-8000-000000000001'))->>'deposit_percent','50','Cliente vê o percentual do sinal');
select throws_ok($$select public.space_payment_settings('e1000000-0000-4000-8000-000000000001')$$,'42501',null,'Cliente não abre a configuração de cobrança');
select public.book_appointment('e2000000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001',
  ((current_date + ((3 - extract(dow from current_date)::int + 7) % 7) + 7)::timestamp + time '12:00') at time zone 'America/Fortaleza',
  'f0000000-0000-4000-8000-0000000000aa', 3000, 30) as paid_booking \gset
select is((select payment_status||'|'||payment_due_cents from public.calendar_entries where id=:'paid_booking'),'pending|1500','Agendamento fica aguardando o sinal de 50%');
select lives_ok(format('select public.claim_payment(%L)',:'paid_booking'),'Cliente informa que já pagou');
select throws_ok(format('select public.mark_payment(%L,true)',:'paid_booking'),'42501',null,'Cliente não confirma o próprio pagamento');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select is((select payment_status from public.list_appointments('space','e1000000-0000-4000-8000-000000000001',current_date,current_date+20) where id=:'paid_booking'),'pending','Dono vê o pagamento pendente');
select is((select count(*) from public.list_appointments('space','e1000000-0000-4000-8000-000000000001',current_date,current_date+20,'payment_pending')),1::bigint,'Filtro de pagamentos pendentes');
select lives_ok(format('select public.mark_payment(%L,true)',:'paid_booking'),'Dono marca como pago');
select is((select payment_status from public.calendar_entries where id=:'paid_booking'),'paid','Pagamento confirmado');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select public.book_appointment('e2000000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001',
  ((current_date + ((3 - extract(dow from current_date)::int + 7) % 7) + 7)::timestamp + time '14:00') at time zone 'America/Fortaleza',
  'f0000000-0000-4000-8000-0000000000ab', 3000, 30) as pending_booking \gset
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000005',true);
select lives_ok($$select public.admin_set_payments_allowed('e1000000-0000-4000-8000-000000000001',false)$$,'Administração desliga o PIX do espaço');
select is((select coalesce(payment_status,'nenhum')||'|'||status from public.calendar_entries where id=:'pending_booking'),'nenhum|confirmed','Reserva aguardando pagamento vira confirmada normal');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select is(public.booking_payment_info('e1000000-0000-4000-8000-000000000001'),null,'Sem liberação o cliente não vê PIX');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select throws_ok($$select public.save_space_payment_settings('e1000000-0000-4000-8000-000000000001',false,'email','pix@barbearia.invalid','Barbearia Estilo','Cidade',50,'','')$$,'42501',null,'Desligado pela administração, o dono não altera o PIX');
reset role;
delete from private.platform_admins where user_id='a0000000-0000-4000-8000-000000000005';
select set_config('request.jwt.claims', json_build_object('amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now())::bigint)))::text, true);
set local role authenticated;
reset role;
-- Foto de perfil.
insert into storage.objects(bucket_id,name) values ('avatars','a0000000-0000-4000-8000-000000000001/avatar-11111111-1111-4111-8111-111111111111.webp');
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select lives_ok($$select public.set_my_avatar('a0000000-0000-4000-8000-000000000001/avatar-11111111-1111-4111-8111-111111111111.webp')$$,'Pessoa define a própria foto');
select throws_ok($$select public.set_my_avatar('a0000000-0000-4000-8000-000000000002/avatar-11111111-1111-4111-8111-111111111111.webp')$$,'22023',null,'Não usa arquivo de outra pessoa');
reset role;

-- Perfis: Dono e Funcionário.
insert into public.professionals(id,establishment_id,display_name) values ('e2000000-0000-4000-8000-000000000009','e1000000-0000-4000-8000-000000000001','Colega RLS');
insert into public.calendar_entries(establishment_id,professional_id,kind,starts_at,ends_at) values
('e1000000-0000-4000-8000-000000000001','e2000000-0000-4000-8000-000000000001','block','2031-01-02 12:00+00','2031-01-02 13:00+00'),
('e1000000-0000-4000-8000-000000000001','e2000000-0000-4000-8000-000000000009','block','2031-01-02 12:00+00','2031-01-02 13:00+00');
select throws_ok($$insert into public.establishment_members values ('e1000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000001','manager',now())$$,'23514',null,'Só existem os perfis Dono e Funcionário');
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select throws_ok($$select public.give_professional_access('e2000000-0000-4000-8000-000000000001','nova@func.invalid',null)$$,'22023',null,'E-mail sem conta exige senha provisória');
select is(public.give_professional_access('e2000000-0000-4000-8000-000000000001','Nova@Func.invalid','SenhaProvisoria1'),'created','Dono cria a conta do funcionário com senha provisória');
select is((select pending_password from public.team_members('e1000000-0000-4000-8000-000000000001') where email='nova@func.invalid'),true,'Conta criada pede troca de senha');
select throws_ok($$select public.give_professional_access('e2000000-0000-4000-8000-000000000009','nova@func.invalid',null)$$,'22023',null,'Uma conta por profissional no mesmo espaço');
select is(public.give_professional_access('e2000000-0000-4000-8000-000000000009','client-b@example.invalid',null),'linked','Conta existente é ligada sem senha');
select is((select count(*) from public.list_appointments('space','e1000000-0000-4000-8000-000000000001','2031-01-01','2031-01-03')),2::bigint,'Dono vê a agenda de todos');
select is((select count(*) from public.list_appointments('space','e1000000-0000-4000-8000-000000000001','2031-01-01','2031-01-03','',20,0,'e2000000-0000-4000-8000-000000000001')),1::bigint,'Dono filtra a agenda por profissional');
reset role;
select set_config('request.jwt.claim.sub',(select id::text from auth.users where email='nova@func.invalid'),true);
set local role authenticated;
select is((select permission from public.my_work() where establishment_id='e1000000-0000-4000-8000-000000000001'),'staff','Funcionário enxerga seu vínculo');
select is((select count(*) from public.list_appointments('space','e1000000-0000-4000-8000-000000000001','2031-01-01','2031-01-03')),1::bigint,'Funcionário vê só a própria agenda');
select is((select count(*) from public.calendar_entries where establishment_id='e1000000-0000-4000-8000-000000000001' and starts_at='2031-01-02 12:00+00'),1::bigint,'Funcionário não lê a agenda dos colegas');
select is((public.dashboard_metrics('e1000000-0000-4000-8000-000000000001','2031-01-01','2031-01-03'))->>'own','true','Indicadores do funcionário são só dele');
select throws_ok($$select public.save_space('e1000000-0000-4000-8000-000000000001','Ataque','','rls-barbearia','Cidade Teste RLS','Centro','America/Fortaleza',120)$$,'42501',null,'Funcionário não edita o espaço');
select throws_ok($$select public.block_local('e2000000-0000-4000-8000-000000000001','2031-02-01 10:00','2031-02-01 11:00')$$,'42501',null,'Funcionário não cria bloqueios');
select throws_ok($$select public.space_billing('e1000000-0000-4000-8000-000000000001')$$,'42501',null,'Funcionário não vê a assinatura');
select throws_ok($$select * from public.team_members('e1000000-0000-4000-8000-000000000001')$$,'42501',null,'Funcionário não vê a equipe');
select throws_ok($$select public.give_professional_access('e2000000-0000-4000-8000-000000000009','x@func.invalid','SenhaProvisoria1')$$,'42501',null,'Funcionário não dá acessos');
select throws_ok('select * from private.professional_accounts','42501',null,'Vínculos não são acessíveis pela API');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select lives_ok($$select public.remove_professional_access('e2000000-0000-4000-8000-000000000001')$$,'Dono remove o acesso');
select is((select count(*) from public.team_members('e1000000-0000-4000-8000-000000000001') where email='nova@func.invalid'),0::bigint,'Sem vínculo, a pessoa sai da equipe');
reset role;
select is((select count(*) from auth.users where email='nova@func.invalid'),1::bigint,'A conta continua existindo como cliente');

-- Agenda de todos os empregos (escopo work).
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000002',true);
select is((select count(*) from public.list_appointments('work',null,'2031-01-01','2031-01-03')),1::bigint,'Funcionário vê a agenda de todos os seus vínculos');
select is((select count(*) from public.list_appointments('work',null,'2031-01-01','2031-01-03') where professional_id <> 'e2000000-0000-4000-8000-000000000009'),0::bigint,'Escopo work não traz agenda de colegas');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select is((select count(*) from public.list_appointments('work',null,'2031-01-01','2031-01-03')),0::bigint,'Cliente sem vínculo não vê agenda de trabalho');
reset role;

-- Mesma pessoa em dois espaços não pode ter expediente no mesmo horário.
insert into private.professional_accounts(professional_id,establishment_id,user_id) values ('e2000000-0000-4000-8000-000000000002','e1000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000002');
select lives_ok($$insert into public.weekly_availability(establishment_id,professional_id,weekday,start_minute,end_minute) values ('e1000000-0000-4000-8000-000000000001','e2000000-0000-4000-8000-000000000009',5,540,720)$$,'Expediente no primeiro espaço');
select throws_ok($$insert into public.weekly_availability(establishment_id,professional_id,weekday,start_minute,end_minute) values ('e1000000-0000-4000-8000-000000000002','e2000000-0000-4000-8000-000000000002',5,600,660)$$,'P0001',null,'Mesmo horário em outro espaço é recusado');
select lives_ok($$insert into public.weekly_availability(establishment_id,professional_id,weekday,start_minute,end_minute) values ('e1000000-0000-4000-8000-000000000002','e2000000-0000-4000-8000-000000000002',5,720,900)$$,'Horário logo depois, em outro espaço, é aceito');
select lives_ok($$insert into public.weekly_availability(establishment_id,professional_id,weekday,start_minute,end_minute) values ('e1000000-0000-4000-8000-000000000002','e2000000-0000-4000-8000-000000000002',4,540,720)$$,'Mesmo horário em outro dia é aceito');
insert into public.weekly_availability(establishment_id,professional_id,weekday,start_minute,end_minute) values ('e1000000-0000-4000-8000-000000000003','e2000000-0000-4000-8000-000000000003',5,500,560);
select throws_ok($$insert into private.professional_accounts(professional_id,establishment_id,user_id) values ('e2000000-0000-4000-8000-000000000003','e1000000-0000-4000-8000-000000000003','a0000000-0000-4000-8000-000000000002')$$,'P0001',null,'Ligar a conta a espaço com horário em conflito é recusado');
update public.professionals set active=false where id='e2000000-0000-4000-8000-000000000003';
select lives_ok($$insert into private.professional_accounts(professional_id,establishment_id,user_id) values ('e2000000-0000-4000-8000-000000000003','e1000000-0000-4000-8000-000000000003','a0000000-0000-4000-8000-000000000002')$$,'Profissional inativo não conta');
select throws_ok($$update public.professionals set active=true where id='e2000000-0000-4000-8000-000000000003'$$,'P0001',null,'Reativar com horário em conflito é recusado');
delete from private.professional_accounts where professional_id in ('e2000000-0000-4000-8000-000000000002','e2000000-0000-4000-8000-000000000003');
delete from public.weekly_availability where weekday in (4,5) and professional_id in ('e2000000-0000-4000-8000-000000000002','e2000000-0000-4000-8000-000000000003','e2000000-0000-4000-8000-000000000009');
update public.professionals set active=true where id='e2000000-0000-4000-8000-000000000003';

-- Segurança de sessão.
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select set_config('request.jwt.claims', json_build_object('amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now())::bigint - 3600)))::text, true);
select throws_ok($$select public.save_space_payment_settings('e1000000-0000-4000-8000-000000000001',false,'email','pix@barbearia.invalid','Barbearia Estilo','Cidade',50,'','')$$,'42501',null,'Senha confirmada há mais de 10 min não altera o PIX');
select throws_ok($$select public.remove_professional_access('e2000000-0000-4000-8000-000000000009')$$,'42501',null,'Senha antiga não mexe na equipe');
select lives_ok($$select public.save_space('e1000000-0000-4000-8000-000000000001','Barbearia Estilo','Corte e barba','rls-barbearia','Cidade Teste RLS','Centro','America/Fortaleza',120)$$,'Edição comum não pede a senha de novo');
select set_config('request.jwt.claims', json_build_object('amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now())::bigint)))::text, true);
select throws_ok($$select public.give_professional_access('e2000000-0000-4000-8000-000000000009','fraca@func.invalid','senhafraca12')$$,'22023',null,'Senha provisória fraca é recusada');
reset role;
insert into auth.mfa_factors(id,user_id,status,factor_type,created_at,updated_at) values ('c1000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000003','verified','totp',now(),now());
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select throws_ok($$select public.save_space('e1000000-0000-4000-8000-000000000001','Barbearia Estilo','Corte e barba','rls-barbearia','Cidade Teste RLS','Centro','America/Fortaleza',120)$$,'42501',null,'Com duas etapas ativadas, só a senha não basta');
select set_config('request.jwt.claims', json_build_object('aal','aal2','amr', json_build_array(json_build_object('method','totp','timestamp', extract(epoch from now())::bigint)))::text, true);
select lives_ok($$select public.save_space('e1000000-0000-4000-8000-000000000001','Barbearia Estilo','Corte e barba','rls-barbearia','Cidade Teste RLS','Centro','America/Fortaleza',120)$$,'Senha + código libera o painel');
reset role;
delete from auth.mfa_factors where id='c1000000-0000-4000-8000-000000000001';
select set_config('request.jwt.claims', json_build_object('amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now())::bigint)))::text, true);

-- Bloqueio após 5 senhas erradas.
select is((select private.hook_password_verification_attempt('{"user_id":"a0000000-0000-4000-8000-000000000002","valid":false}'::jsonb)->>'decision' from generate_series(1,4) offset 3),'continue','Até 4 erros o login segue normal');
select is(private.hook_password_verification_attempt('{"user_id":"a0000000-0000-4000-8000-000000000002","valid":false}'::jsonb)->>'decision','reject','5º erro bloqueia a conta');
select is(private.hook_password_verification_attempt('{"user_id":"a0000000-0000-4000-8000-000000000002","valid":true}'::jsonb)->>'decision','reject','Bloqueada, nem a senha certa entra');
update private.login_attempts set locked_until = now() - interval '1 minute' where user_id = 'a0000000-0000-4000-8000-000000000002';
select is(private.hook_password_verification_attempt('{"user_id":"a0000000-0000-4000-8000-000000000002","valid":true}'::jsonb)->>'decision','continue','Depois de 2 minutos a senha certa entra');
select is((select count(*) from private.login_attempts where user_id = 'a0000000-0000-4000-8000-000000000002'),0::bigint,'Login certo zera as tentativas');
set local role authenticated;
select throws_ok($$select private.hook_password_verification_attempt('{"user_id":"a0000000-0000-4000-8000-000000000002","valid":true}'::jsonb)$$,'42501',null,'O app não chama o hook de login');
reset role;

-- Formas de pagamento no local.
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select throws_ok($$select public.save_payment_methods('e1000000-0000-4000-8000-000000000001','{}')$$,'22023',null,'Precisa marcar pelo menos uma forma');
select throws_ok($$select public.save_payment_methods('e1000000-0000-4000-8000-000000000001','{boleto}')$$,'22023',null,'Forma desconhecida é recusada');
select lives_ok($$select public.save_payment_methods('e1000000-0000-4000-8000-000000000001','{credit,cash,credit}')$$,'Dono salva as formas aceitas');
select is((select payment_methods from public.establishments where id='e1000000-0000-4000-8000-000000000001'),'{cash,credit}'::text[],'Formas salvas sem repetição');
select throws_ok($$select public.save_payment_methods('e1000000-0000-4000-8000-000000000002','{cash}')$$,'42501',null,'Não altera formas de outro espaço');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select throws_ok($$select public.book_appointment('e2000000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001',
  ((current_date + ((3 - extract(dow from current_date)::int + 7) % 7) + 7)::timestamp + time '15:00') at time zone 'America/Fortaleza',
  'f0000000-0000-4000-8000-0000000000ac', 3000, 30)$$,'22023',null,'Espaço com formas configuradas exige a escolha');
select public.book_appointment('e2000000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001',
  ((current_date + ((3 - extract(dow from current_date)::int + 7) % 7) + 7)::timestamp + time '15:00') at time zone 'America/Fortaleza',
  'f0000000-0000-4000-8000-0000000000ad', 3000, 30, 'credit') as method_booking \gset
select is((select payment_method from public.calendar_entries where id=:'method_booking'),'credit','Agendamento guarda a forma escolhida');
select throws_ok(format('select public.set_payment_method(%L,%L)',:'method_booking','pix'),'22023',null,'Forma não aceita pelo espaço é recusada');
select lives_ok(format('select public.set_payment_method(%L,%L)',:'method_booking','cash'),'Cliente troca a forma de pagamento');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000002',true);
select throws_ok(format('select public.set_payment_method(%L,%L)',:'method_booking','credit'),'22023',null,'Outro cliente não troca a forma');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select is((select payment_method||'|'||array_to_string(space_payment_methods,',') from public.list_appointments('space','e1000000-0000-4000-8000-000000000001',current_date,current_date+20) where id=:'method_booking'),'cash|cash,credit','Dono vê a forma escolhida na agenda');
reset role;

-- Uma conta, um aparelho por vez.
select is(private.hook_custom_access_token('{"user_id":"a0000000-0000-4000-8000-000000000003","authentication_method":"password","claims":{"session_id":"d0000000-0000-4000-8000-00000000000a","sub":"a0000000-0000-4000-8000-000000000003"}}'::jsonb)->'claims'->>'session_id','d0000000-0000-4000-8000-00000000000a','Login marca a sessão ativa e mantém os dados do token');
select ok(private.hook_custom_access_token('{"user_id":"a0000000-0000-4000-8000-000000000003","authentication_method":"token_refresh","claims":{"session_id":"d0000000-0000-4000-8000-00000000000a"}}'::jsonb) ? 'claims','Sessão ativa renova o token');
select ok(private.hook_custom_access_token('{"user_id":"a0000000-0000-4000-8000-000000000003","authentication_method":"password","claims":{"session_id":"d0000000-0000-4000-8000-00000000000b"}}'::jsonb) ? 'claims','Login em outro aparelho é aceito');
select is((private.hook_custom_access_token('{"user_id":"a0000000-0000-4000-8000-000000000003","authentication_method":"token_refresh","claims":{"session_id":"d0000000-0000-4000-8000-00000000000a"}}'::jsonb))->'error'->>'http_code','403','Aparelho antigo não renova mais o token');
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select set_config('request.jwt.claims', json_build_object('session_id','d0000000-0000-4000-8000-00000000000a','amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now())::bigint)))::text, true);
select is(public.session_active(),false,'Aparelho antigo descobre que foi desconectado');
select throws_ok($$select public.space_payments_allowed('e1000000-0000-4000-8000-000000000001')$$,'42501',null,'Aparelho antigo não acessa o painel');
select set_config('request.jwt.claims', json_build_object('session_id','d0000000-0000-4000-8000-00000000000b','amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now())::bigint)))::text, true);
select is(public.session_active(),true,'Aparelho novo continua conectado');
select lives_ok($$select public.space_payments_allowed('e1000000-0000-4000-8000-000000000001')$$,'Aparelho novo acessa o painel');
select set_config('request.jwt.claims', json_build_object('session_id','d0000000-0000-4000-8000-00000000000a','amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now() - interval '1 hour')::bigint)))::text, true);
select is(public.claim_session(),false,'Aparelho antigo não pega a conta de volta');
select set_config('request.jwt.claims', json_build_object('session_id','d0000000-0000-4000-8000-00000000000b','amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now())::bigint)))::text, true);
select lives_ok('select public.end_all_sessions()','Sair de todos os aparelhos');
select is(public.session_active(),false,'Depois de sair de todos, nenhuma sessão continua valendo');
select set_config('request.jwt.claims', json_build_object('amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now())::bigint)))::text, true);
reset role;
-- Com duas etapas: só a senha não derruba o aparelho atual.
select private.hook_custom_access_token('{"user_id":"a0000000-0000-4000-8000-000000000003","authentication_method":"password","claims":{"session_id":"d0000000-0000-4000-8000-00000000000e","aal":"aal2"}}'::jsonb);
insert into auth.mfa_factors(id,user_id,status,factor_type) values ('c1000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000003','verified','totp');
select ok(private.hook_custom_access_token('{"user_id":"a0000000-0000-4000-8000-000000000003","authentication_method":"password","claims":{"session_id":"d0000000-0000-4000-8000-00000000000f","aal":"aal1"}}'::jsonb) ? 'claims','Senha certa sem o código chega na tela do código');
select is((select session_id::text from private.active_sessions where user_id='a0000000-0000-4000-8000-000000000003'),'d0000000-0000-4000-8000-00000000000e','Só a senha não derruba o aparelho atual');
set local role authenticated;
select set_config('request.jwt.claims', json_build_object('session_id','d0000000-0000-4000-8000-00000000000f','aal','aal1','amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now())::bigint)))::text, true);
select is((public.session_status())->>'active','true','Quem está na tela do código não é desconectado');
select is(public.claim_session(),true,'Sem o código, o app também não troca o aparelho');
reset role;
select is((select session_id::text from private.active_sessions where user_id='a0000000-0000-4000-8000-000000000003'),'d0000000-0000-4000-8000-00000000000e','Aparelho atual continua ativo');
update private.pending_logins set attempted_at = now() - interval '5 minutes' where user_id='a0000000-0000-4000-8000-000000000003';
set local role authenticated;
select set_config('request.jwt.claims', json_build_object('session_id','d0000000-0000-4000-8000-00000000000e','aal','aal2','amr', json_build_array(json_build_object('method','totp','timestamp', extract(epoch from now())::bigint)))::text, true);
select ok((public.session_status())->>'alert_at' is not null,'Aparelho atual é avisado da senha digitada em outro lugar');
select lives_ok('select public.dismiss_login_alert()','Dono dispensa o aviso');
select ok((public.session_status())->>'alert_at' is null,'Aviso some depois de dispensado');
reset role;
select private.hook_custom_access_token('{"user_id":"a0000000-0000-4000-8000-000000000003","authentication_method":"password","claims":{"session_id":"d0000000-0000-4000-8000-00000000000f","aal":"aal1"}}'::jsonb);
select ok(private.hook_custom_access_token('{"user_id":"a0000000-0000-4000-8000-000000000003","authentication_method":"totp","claims":{"session_id":"d0000000-0000-4000-8000-00000000000f","aal":"aal2"}}'::jsonb) ? 'claims','Código certo conclui o login');
select is((select session_id::text from private.active_sessions where user_id='a0000000-0000-4000-8000-000000000003'),'d0000000-0000-4000-8000-00000000000f','Com o código, o aparelho novo assume a conta');
select is((select count(*) from private.pending_logins where user_id='a0000000-0000-4000-8000-000000000003'),0::bigint,'Login concluído não gera aviso');
delete from auth.mfa_factors where id='c1000000-0000-4000-8000-000000000002';
select set_config('request.jwt.claims', json_build_object('amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now())::bigint)))::text, true);
delete from private.active_sessions where user_id='a0000000-0000-4000-8000-000000000003';

-- Avisos de cancelamento e remarcação.
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select public.book_appointment('e2000000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001',
  ((current_date + ((3 - extract(dow from current_date)::int + 7) % 7) + 7)::timestamp + time '10:00') at time zone 'America/Fortaleza',
  'f0000000-0000-4000-8000-0000000000ae', 3000, 30, 'cash') as notice_booking \gset
select is((public.unread_notifications())->>'team','0','Agendar não gera aviso');
select lives_ok(format('select public.reschedule_appointment(%L,%L,%L,3000,30)',:'notice_booking',
  (((current_date + ((3 - extract(dow from current_date)::int + 7) % 7) + 7)::timestamp + time '11:00') at time zone 'America/Fortaleza')::text,
  'f0000000-0000-4000-8000-0000000000af'),'Cliente remarca');
select is((public.unread_notifications())->>'customer','0','Quem remarcou não recebe aviso');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select is((public.unread_notifications())->>'team','1','Dono é avisado da remarcação feita pelo cliente');
select is((select rescheduled_by||'|'||(original_starts_at < starts_at)::text from public.list_appointments('space','e1000000-0000-4000-8000-000000000001',current_date,current_date+20) where id=:'notice_booking'),'customer|true','Agenda mostra que foi remarcado pelo cliente e guarda o horário original');
select is((select count(*) from public.list_appointments('space','e1000000-0000-4000-8000-000000000001',current_date,current_date+20,'rescheduled') where id=:'notice_booking'),1::bigint,'Filtro de remarcados');
select is((select kind||'|'||(data->>'customer_name') from public.my_notifications('team') limit 1),'rescheduled|Cliente A editado','Aviso traz o tipo e o nome do cliente');
select lives_ok(format('select public.change_appointment(%L,%L,%L)',:'notice_booking','cancelled','Profissional indisponível'),'Dono cancela com motivo');
select lives_ok($$select public.mark_notifications_read(null,'team')$$,'Dono marca os avisos como vistos');
select is((public.unread_notifications())->>'team','0','Avisos vistos somem da contagem');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select is((public.unread_notifications())->>'customer','1','Cliente é avisado do cancelamento feito pelo espaço');
select is((select kind||'|'||(data->>'reason')||'|'||(data->>'space_name') from public.my_notifications('customer') limit 1),'cancelled|Profissional indisponível|Barbearia Estilo','Aviso traz o motivo e o espaço');
reset role;
select id as client_notice from private.notifications where user_id='a0000000-0000-4000-8000-000000000001' limit 1 \gset
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000002',true);
select is((select count(*) from public.my_notifications()),0::bigint,'Outra pessoa não vê os avisos');
select lives_ok(format('select public.mark_notifications_read(array[%L]::uuid[])',:'client_notice'),'Marcar aviso de outra pessoa não faz nada');
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000001',true);
select is((public.unread_notifications())->>'customer','1','Aviso do cliente continua não visto');
select throws_ok('select * from private.notifications','42501',null,'Avisos não são acessíveis direto pela API');
reset role;

-- Teste grátis e assinatura.
select is((select status from private.billing_state('e1000000-0000-4000-8000-000000000001')),'trial','Espaço novo começa no teste grátis');
select ok((select days_left between 6 and 7 from private.billing_state('e1000000-0000-4000-8000-000000000001')),'Teste grátis padrão de 7 dias');
update private.space_billing set trial_ends_at=now()-interval '1 minute' where establishment_id='e1000000-0000-4000-8000-000000000001';
set local role anon;
select is((select count(*) from public.establishments where id='e1000000-0000-4000-8000-000000000001'),0::bigint,'Teste vencido some do catálogo');
select is((select count(*) from public.available_slots('e2000000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000001',current_date+1)),0::bigint,'Teste vencido não mostra horários');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000003',true);
select is((public.space_billing('e1000000-0000-4000-8000-000000000001'))->>'status','trial_expired','Responsável vê o teste vencido');
select throws_ok($$select public.save_space('e1000000-0000-4000-8000-000000000001','Bloqueado','','rls-barbearia','Cidade Teste RLS','Centro','America/Fortaleza',120)$$,'42501',null,'Teste vencido bloqueia edição');
select throws_ok($$select public.admin_set_billing('e1000000-0000-4000-8000-000000000001','courtesy')$$,'42501',null,'Responsável não libera o próprio espaço');
select throws_ok('select public.admin_platform_settings()','42501',null,'Configurações de cobrança são exclusivas da administração');
select throws_ok('select * from private.space_billing','42501',null,'Dados de cobrança não são acessíveis pela API');
reset role;
insert into private.platform_admins(user_id) values ('a0000000-0000-4000-8000-000000000005') on conflict do nothing;
select set_config('request.jwt.claims', json_build_object('aal','aal2','amr', json_build_array(json_build_object('method','totp','timestamp', extract(epoch from now())::bigint)))::text, true);
set local role authenticated;
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000005',true);
select lives_ok($$select public.admin_set_billing('e1000000-0000-4000-8000-000000000001','register_payment')$$,'Administração registra pagamento');
select is((select status from public.admin_billing_list('Barbearia Estilo') where id='e1000000-0000-4000-8000-000000000001'),'active','Pagamento libera o espaço');
select lives_ok($$select public.admin_set_billing('e1000000-0000-4000-8000-000000000001','suspend',null,null,'Teste')$$,'Administração suspende');
select is((select blocked from public.admin_billing_list('Barbearia Estilo') where id='e1000000-0000-4000-8000-000000000001'),true,'Suspensão bloqueia o espaço');
select throws_ok($$select public.admin_save_platform_settings(7,3,'Plano',4990,30,'cpf','123','Zelupia','Cidade','','')$$,'22023',null,'Chave PIX inválida é recusada');
select lives_ok($$select public.admin_save_platform_settings(7,3,'Plano',4990,30,'email','pix@zelupia.com','Zelupia','Cidade','','')$$,'Chave PIX válida é salva');
reset role;
-- Super Admin também segue "uma conta, um aparelho": sessão antiga perde o acesso, mesmo com MFA.
insert into private.active_sessions(user_id,session_id) values ('a0000000-0000-4000-8000-000000000005','d0000000-0000-4000-8000-0000000000a5');
select set_config('request.jwt.claims', json_build_object('session_id','d0000000-0000-4000-8000-0000000000a6','aal','aal2','amr', json_build_array(json_build_object('method','totp','timestamp', extract(epoch from now())::bigint)))::text, true);
set local role authenticated;
select throws_ok('select public.admin_platform_settings()','42501',null,'Super Admin em aparelho antigo perde o acesso');
select set_config('request.jwt.claims', json_build_object('session_id','d0000000-0000-4000-8000-0000000000a5','aal','aal2','amr', json_build_array(json_build_object('method','totp','timestamp', extract(epoch from now())::bigint)))::text, true);
select lives_ok('select public.admin_platform_settings()','Super Admin no aparelho ativo continua com acesso');
reset role;
delete from private.active_sessions where user_id='a0000000-0000-4000-8000-000000000005';
delete from private.platform_admins where user_id='a0000000-0000-4000-8000-000000000005';
select set_config('request.jwt.claims', json_build_object('amr', json_build_array(json_build_object('method','password','timestamp', extract(epoch from now())::bigint)))::text, true);
select * from finish();
rollback;
