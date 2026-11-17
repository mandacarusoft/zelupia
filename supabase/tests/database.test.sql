begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select no_plan();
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
insert into public.profiles (id, display_name) values
('a0000000-0000-4000-8000-000000000001','Cliente A'),
('a0000000-0000-4000-8000-000000000002','Cliente B');
insert into public.establishment_members (establishment_id,user_id,permission) values
('e1000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000003','owner'),
('e1000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000004','owner'),
('e1000000-0000-4000-8000-000000000001','a0000000-0000-4000-8000-000000000005','viewer');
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
select set_config('request.jwt.claim.sub','a0000000-0000-4000-8000-000000000005',true);
select throws_ok($$select public.save_space('e1000000-0000-4000-8000-000000000001','Ataque','Ataque viewer','rls-barbearia','Cidade Teste RLS','Centro','America/Fortaleza',120)$$,'42501',null,'Viewer não edita estabelecimento');
reset role;

select throws_ok($$insert into public.calendar_entries(establishment_id,professional_id,kind,starts_at,ends_at) values ('e1000000-0000-4000-8000-000000000001','e2000000-0000-4000-8000-000000000001','block','2030-01-02 12:15+00','2030-01-02 13:00+00')$$,'23P01',null,'Bloqueio não pode sobrepor reserva');
select lives_ok($$insert into public.calendar_entries(establishment_id,professional_id,kind,starts_at,ends_at) values ('e1000000-0000-4000-8000-000000000001','e2000000-0000-4000-8000-000000000001','block','2030-01-02 12:30+00','2030-01-02 13:00+00')$$,'Horários consecutivos permitidos');
select throws_ok($$insert into public.calendar_entries(establishment_id,professional_id,kind,starts_at,ends_at) values ('e1000000-0000-4000-8000-000000000002','e2000000-0000-4000-8000-000000000001','block','2030-01-03 12:00+00','2030-01-03 13:00+00')$$,'23503',null,'Profissional não pode pertencer a outro estabelecimento');
select throws_ok($$insert into public.services(establishment_id,category_id,name,price_cents,duration_minutes) values ('e1000000-0000-4000-8000-000000000001','rls-barbearia','Preço inválido',-10,30)$$,'23514',null,'Preço negativo é rejeitado no banco');
select throws_ok($$update public.establishments set timezone='Fuso/Inexistente' where id='e1000000-0000-4000-8000-000000000001'$$,'23514',null,'Fuso inválido rejeitado');
select throws_ok($$insert into public.professional_services(professional_id,service_id,establishment_id) values ('e2000000-0000-4000-8000-000000000001','e3000000-0000-4000-8000-000000000003','e1000000-0000-4000-8000-000000000001')$$,'23503',null,'Serviço de outro estabelecimento é rejeitado');
select * from finish();
rollback;
