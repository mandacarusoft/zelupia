-- Dados exclusivamente fictícios. Reexecutável sem sobrescrever alterações existentes.
insert into public.categories (id, name, description, display_order) values
('barbearia','Barbearia','Corte, barba e estilo',1),
('cabelo','Cabelo','Um novo olhar para você',2),
('unhas','Unhas','Cuidado em cada detalhe',3),
('sobrancelhas','Sobrancelhas','Realce a sua expressão',4)
on conflict do nothing;

insert into public.establishments (id, slug, name, category_id, city, neighborhood, description, image_path, published, is_demo, review_status) values
('10000000-0000-4000-8000-000000000001','barbearia-estilo','Barbearia Estilo','barbearia','Ipaumirim','Canaúna','Corte masculino · Barba · Acabamento','/images/barbearia.webp',true,true,'approved'),
('10000000-0000-4000-8000-000000000002','studio-bella','Studio Bella','unhas','Ipaumirim','Centro','Manicure · Pedicure · Esmaltação','/images/unhas.webp',true,true,'approved'),
('10000000-0000-4000-8000-000000000003','espaco-essencia','Espaço Essência','cabelo','Ipaumirim','Centro','Corte feminino · Escova · Hidratação','/images/cabelo.webp',true,true,'approved'),
('10000000-0000-4000-8000-000000000004','olhar-studio','Olhar Studio','sobrancelhas','Ipaumirim','Canaúna','Design · Henna · Cuidado com o olhar','/images/sobrancelhas.webp',true,true,'approved'),
('10000000-0000-4000-8000-000000000005','atelier-cuidado','Ateliê do Cuidado','cabelo','Lavras da Mangabeira','Centro','Corte · Coloração · Tratamentos','/images/cabelo.webp',true,true,'approved')
on conflict do nothing;

insert into public.professionals (id, establishment_id, display_name, bio)
select ('20000000-0000-4000-8000-' || lpad(n::text,12,'0'))::uuid,
('10000000-0000-4000-8000-' || lpad(n::text,12,'0'))::uuid,
'Profissional exemplo ' || n, 'Perfil fictício para desenvolvimento local.' from generate_series(1,5) n
on conflict do nothing;

insert into public.services (id, establishment_id, category_id, name, price_cents, duration_minutes) values
('30000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','barbearia','Corte masculino',3000,30),
('30000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001','barbearia','Barba',3500,30),
('30000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000002','unhas','Manicure',2500,40),
('30000000-0000-4000-8000-000000000004','10000000-0000-4000-8000-000000000002','unhas','Pedicure',3000,40),
('30000000-0000-4000-8000-000000000005','10000000-0000-4000-8000-000000000003','cabelo','Corte feminino',4500,60),
('30000000-0000-4000-8000-000000000006','10000000-0000-4000-8000-000000000003','cabelo','Escova',5000,45),
('30000000-0000-4000-8000-000000000007','10000000-0000-4000-8000-000000000004','sobrancelhas','Design de sobrancelhas',2000,30),
('30000000-0000-4000-8000-000000000008','10000000-0000-4000-8000-000000000004','sobrancelhas','Design com henna',3500,40),
('30000000-0000-4000-8000-000000000009','10000000-0000-4000-8000-000000000005','cabelo','Corte',4000,40),
('30000000-0000-4000-8000-000000000010','10000000-0000-4000-8000-000000000005','cabelo','Coloração',9000,90)
on conflict do nothing;

insert into public.professional_services (professional_id, service_id, establishment_id)
select p.id, s.id, s.establishment_id from public.professionals p join public.services s on s.establishment_id = p.establishment_id
where p.id::text like '20000000-0000-4000-8000-%' and s.id::text like '30000000-0000-4000-8000-%'
on conflict do nothing;

-- Horários fixos semanais fictícios, sem prometer vagas para hoje.
insert into public.weekly_availability (id, establishment_id, professional_id, weekday, start_minute, end_minute)
select ('40000000-0000-4000-8000-' || lpad((n*10 + d)::text,12,'0'))::uuid,
('10000000-0000-4000-8000-' || lpad(n::text,12,'0'))::uuid,
('20000000-0000-4000-8000-' || lpad(n::text,12,'0'))::uuid,
d,540,1080 from generate_series(1,5) n cross join generate_series(1,5) d
on conflict do nothing;

-- Não criar usuários/senhas nem avaliações falsas; não ocupar agenda no seed.
