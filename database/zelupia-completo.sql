-- ZELUPIA: estrutura E dados FICTÍCIOS para ambiente de desenvolvimento novo.
-- Requer infraestrutura Supabase Auth/roles já provisionada.
-- Não reaplicar em banco inicializado, não usar seed em produção.
BEGIN;
-- Migration: 20261117001951_initial_schema.sql
-- Zelupia: estrutura inicial para PostgreSQL 17+ / Supabase.
-- Requer schemas auth e extensions e roles anon/authenticated do Supabase.
-- A stack local cria o banco e a infraestrutura de Auth antes desta migration.
create extension if not exists btree_gist with schema extensions;
create extension if not exists unaccent with schema extensions;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (char_length(btrim(display_name)) between 1 and 120),
  phone text check (phone is null or char_length(phone) between 8 and 30),
  created_at timestamptz not null default now()
);
comment on table public.profiles is 'Dados privados; cada usuário acessa somente o próprio perfil.';

create table public.categories (
  id text primary key check (id ~ '^[a-z0-9-]+$'),
  name text not null check (char_length(name) between 1 and 80),
  description text not null default '',
  display_order integer not null default 0,
  active boolean not null default true
);

create table public.establishments (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9-]+$'),
  name text not null check (char_length(btrim(name)) between 1 and 150),
  category_id text not null references public.categories(id),
  description text not null default '' check (char_length(description) <= 2000),
  city text not null check (char_length(btrim(city)) between 1 and 100),
  state_code text not null default 'CE' check (state_code ~ '^[A-Z]{2}$'),
  neighborhood text not null check (char_length(btrim(neighborhood)) between 1 and 100),
  timezone text not null default 'America/Fortaleza',
  image_path text not null default '/images/cabelo.webp' check (image_path ~ '^/images/[a-z0-9-]+\.webp$'),
  published boolean not null default false,
  is_demo boolean not null default false,
  created_at timestamptz not null default now()
);
comment on table public.establishments is 'Somente informações públicas; não incluir contatos privados, dados de clientes ou credenciais.';
create index establishments_city_catalog_idx on public.establishments(city, category_id, name) where published;
create index establishments_category_idx on public.establishments(category_id);

create table public.establishment_members (
  establishment_id uuid not null references public.establishments(id),
  user_id uuid not null references auth.users(id) on delete cascade,
  permission text not null check (permission in ('owner', 'manager', 'viewer')),
  created_at timestamptz not null default now(),
  primary key (establishment_id, user_id)
);
create index establishment_members_user_idx on public.establishment_members(user_id, establishment_id);
comment on table public.establishment_members is 'Concessão de acesso apenas por procedimento administrativo confiável; usuários não podem criar nem alterar associações.';

create table public.professionals (
  id uuid primary key default gen_random_uuid(),
  establishment_id uuid not null references public.establishments(id),
  display_name text not null check (char_length(btrim(display_name)) between 1 and 120),
  bio text not null default '' check (char_length(bio) <= 1000),
  active boolean not null default true,
  unique (id, establishment_id)
);
create index professionals_establishment_idx on public.professionals(establishment_id);

create table public.services (
  id uuid primary key default gen_random_uuid(),
  establishment_id uuid not null references public.establishments(id),
  category_id text not null references public.categories(id),
  name text not null check (char_length(btrim(name)) between 1 and 120),
  description text not null default '' check (char_length(description) <= 1000),
  price_cents integer not null check (price_cents >= 0),
  duration_minutes integer not null check (duration_minutes between 5 and 720),
  buffer_minutes integer not null default 0 check (buffer_minutes between 0 and 120),
  active boolean not null default true,
  unique (id, establishment_id)
);
create index services_establishment_idx on public.services(establishment_id, active);
create index services_category_idx on public.services(category_id);

create table public.professional_services (
  professional_id uuid not null,
  service_id uuid not null,
  establishment_id uuid not null,
  primary key (professional_id, service_id, establishment_id),
  foreign key (professional_id, establishment_id) references public.professionals(id, establishment_id),
  foreign key (service_id, establishment_id) references public.services(id, establishment_id)
);
create index professional_services_service_idx on public.professional_services(service_id, establishment_id);
create index professional_services_establishment_idx on public.professional_services(establishment_id);

-- Minutos desde meia-noite no fuso do estabelecimento. Intervalos [início,fim).
create table public.weekly_availability (
  id uuid primary key default gen_random_uuid(),
  establishment_id uuid not null,
  professional_id uuid not null,
  weekday smallint not null check (weekday between 0 and 6),
  start_minute integer not null check (start_minute between 0 and 1439),
  end_minute integer not null check (end_minute between 1 and 1440),
  check (end_minute > start_minute),
  foreign key (professional_id, establishment_id) references public.professionals(id, establishment_id),
  exclude using gist (professional_id with =, weekday with =, int4range(start_minute, end_minute, '[)') with &&)
);
create index weekly_availability_establishment_idx on public.weekly_availability(establishment_id);

-- Uma só tabela de ocupação evita a corrida entre bloqueios e reservas.
-- Escrita pelo cliente permanece desabilitada até a RPC transacional da etapa de reservas.
create table public.calendar_entries (
  id uuid primary key default gen_random_uuid(),
  establishment_id uuid not null,
  professional_id uuid not null,
  kind text not null check (kind in ('appointment', 'block')),
  status text not null default 'confirmed' check (status in ('confirmed', 'cancelled', 'completed')),
  customer_id uuid references auth.users(id),
  service_id uuid,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  service_name_snapshot text,
  price_cents_snapshot integer check (price_cents_snapshot >= 0),
  duration_minutes_snapshot integer check (duration_minutes_snapshot between 5 and 720),
  buffer_minutes_snapshot integer check (buffer_minutes_snapshot between 0 and 120),
  idempotency_key uuid,
  created_at timestamptz not null default now(),
  check (isfinite(starts_at) and isfinite(ends_at) and ends_at > starts_at),
  check ((kind = 'block' and customer_id is null and service_id is null and status in ('confirmed','cancelled') and service_name_snapshot is null and price_cents_snapshot is null and duration_minutes_snapshot is null and buffer_minutes_snapshot is null and idempotency_key is null)
    or (kind = 'appointment' and customer_id is not null and service_id is not null and service_name_snapshot is not null and price_cents_snapshot is not null and duration_minutes_snapshot is not null and buffer_minutes_snapshot is not null and idempotency_key is not null)),
  check (kind <> 'appointment' or ends_at = starts_at + (duration_minutes_snapshot + buffer_minutes_snapshot) * interval '1 minute'),
  foreign key (professional_id, establishment_id) references public.professionals(id, establishment_id),
  foreign key (service_id, establishment_id) references public.services(id, establishment_id),
  foreign key (professional_id, service_id, establishment_id) references public.professional_services(professional_id, service_id, establishment_id),
  unique (customer_id, idempotency_key),
  constraint calendar_no_overlap exclude using gist (professional_id with =, tstzrange(starts_at, ends_at, '[)') with &&) where (status = 'confirmed')
);
create index calendar_customer_idx on public.calendar_entries(customer_id, starts_at);
create index calendar_establishment_idx on public.calendar_entries(establishment_id, starts_at);
create index calendar_service_idx on public.calendar_entries(service_id, establishment_id);
comment on table public.calendar_entries is 'Reservas e bloqueios privados. Não utilizar para expor disponibilidade pública. Escrita apenas via futura RPC validada.';

-- Validação de timezone com tabela oficial de fusos, sem aceitar o fuso do navegador.
create function public.validate_establishment_timezone() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if not exists (select 1 from pg_catalog.pg_timezone_names where name = new.timezone) then
    raise exception 'Fuso horário inválido' using errcode = '23514';
  end if;
  return new;
end;
$$;
revoke all on function public.validate_establishment_timezone() from public, anon, authenticated;
create trigger validate_establishment_timezone before insert or update of timezone on public.establishments for each row execute function public.validate_establishment_timezone();

-- Revogar inclusive privilégios padrão herdados de configurações antigas do Supabase.
revoke all on public.profiles, public.categories, public.establishments, public.establishment_members, public.professionals, public.services, public.professional_services, public.weekly_availability, public.calendar_entries from anon, authenticated;
grant usage on schema public to anon, authenticated;
alter table public.profiles enable row level security;
alter table public.categories enable row level security;
alter table public.establishments enable row level security;
alter table public.establishment_members enable row level security;
alter table public.professionals enable row level security;
alter table public.services enable row level security;
alter table public.professional_services enable row level security;
alter table public.weekly_availability enable row level security;
alter table public.calendar_entries enable row level security;

grant select, insert on public.profiles to authenticated;
grant update (display_name, phone) on public.profiles to authenticated;
create policy profiles_select_self on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy profiles_insert_self on public.profiles for insert to authenticated with check (id = (select auth.uid()));
create policy profiles_update_self on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

grant select on public.categories, public.establishments, public.professionals, public.services, public.professional_services to anon, authenticated;
create policy categories_public_read on public.categories for select to anon, authenticated using (active);
create policy establishments_public_read on public.establishments for select to anon, authenticated using (published);
grant select on public.establishment_members to authenticated;
create policy members_read_self on public.establishment_members for select to authenticated using (user_id = (select auth.uid()));
create policy establishments_member_read on public.establishments for select to authenticated using (exists (select 1 from public.establishment_members m where m.establishment_id = id and m.user_id = (select auth.uid())));
create policy professionals_public_read on public.professionals for select to anon, authenticated using (active and exists (select 1 from public.establishments e where e.id = establishment_id and e.published));
create policy services_public_read on public.services for select to anon, authenticated using (active and exists (select 1 from public.establishments e where e.id = establishment_id and e.published));
create policy professional_services_public_read on public.professional_services for select to anon, authenticated using (exists (select 1 from public.professionals p where p.id = professional_id and p.active) and exists (select 1 from public.services s where s.id = service_id and s.active));

-- Gestores podem editar o catálogo do próprio estabelecimento. Membros não são editáveis.
grant update (name, description, city, state_code, neighborhood, timezone, image_path, published) on public.establishments to authenticated;
create policy establishments_manager_update on public.establishments for update to authenticated
using (exists (select 1 from public.establishment_members m where m.establishment_id = id and m.user_id = (select auth.uid()) and m.permission in ('owner','manager')))
with check (exists (select 1 from public.establishment_members m where m.establishment_id = id and m.user_id = (select auth.uid()) and m.permission in ('owner','manager')));

grant select on public.weekly_availability, public.calendar_entries to authenticated;
create policy weekly_member_read on public.weekly_availability for select to authenticated using (exists (select 1 from public.establishment_members m where m.establishment_id = weekly_availability.establishment_id and m.user_id = (select auth.uid())));
create policy calendar_read_customer on public.calendar_entries for select to authenticated using (customer_id = (select auth.uid()));
create policy calendar_read_member on public.calendar_entries for select to authenticated using (exists (select 1 from public.establishment_members m where m.establishment_id = calendar_entries.establishment_id and m.user_id = (select auth.uid())));

-- Sem políticas de escrita para agenda: negar por padrão até RPC e testes de reserva completos.
-- Sem SECURITY DEFINER; todas as consultas respeitam grants e RLS do usuário.
create function public.search_catalog(p_city text, p_query text default '', p_category text default '', p_sort text default 'name', p_limit integer default 12, p_offset integer default 0)
returns table (id uuid, slug text, name text, category_id text, city text, neighborhood text, description text, image_path text, is_demo boolean, price_cents integer, total_count bigint)
language sql stable security invoker set search_path = '' as $$
  with matching as (
    select e.id, e.slug, e.name, e.category_id, e.city, e.neighborhood, e.description, e.image_path, e.is_demo,
      (select min(s.price_cents) from public.services s where s.establishment_id = e.id and s.active) as price_cents
    from public.establishments e
    where e.published and e.city = p_city
      and (coalesce(p_category, '') = '' or e.category_id = p_category or exists (select 1 from public.services s where s.establishment_id = e.id and s.category_id = p_category and s.active))
      and (btrim(coalesce(p_query, '')) = '' or position(extensions.unaccent(lower(btrim(left(p_query, 160)))) in extensions.unaccent(lower(e.name || ' ' || e.description || ' ' || e.neighborhood))) > 0
        or exists (select 1 from public.services s join public.categories c on c.id = s.category_id where s.establishment_id = e.id and s.active and position(extensions.unaccent(lower(btrim(left(p_query, 160)))) in extensions.unaccent(lower(s.name || ' ' || s.description || ' ' || c.name))) > 0))
  )
  select matching.*, count(*) over () as total_count from matching
  order by case when p_sort = 'price' then matching.price_cents end asc nulls last, matching.name, matching.id
  limit least(greatest(coalesce(p_limit, 12), 1), 24) offset least(greatest(coalesce(p_offset, 0), 0), 10000);
$$;
revoke all on function public.search_catalog(text,text,text,text,integer,integer) from public;
grant execute on function public.search_catalog(text,text,text,text,integer,integer) to anon, authenticated;

-- Dados exclusivamente fictícios. Reexecutável sem sobrescrever alterações existentes.
insert into public.categories (id, name, description, display_order) values
('barbearia','Barbearia','Corte, barba e estilo',1),
('cabelo','Cabelo','Um novo olhar para você',2),
('unhas','Unhas','Cuidado em cada detalhe',3),
('sobrancelhas','Sobrancelhas','Realce a sua expressão',4)
on conflict do nothing;

insert into public.establishments (id, slug, name, category_id, city, neighborhood, description, image_path, published, is_demo) values
('10000000-0000-4000-8000-000000000001','barbearia-estilo','Barbearia Estilo','barbearia','Ipaumirim','Canaúna','Corte masculino · Barba · Acabamento','/images/barbearia.webp',true,true),
('10000000-0000-4000-8000-000000000002','studio-bella','Studio Bella','unhas','Ipaumirim','Centro','Manicure · Pedicure · Esmaltação','/images/unhas.webp',true,true),
('10000000-0000-4000-8000-000000000003','espaco-essencia','Espaço Essência','cabelo','Ipaumirim','Centro','Corte feminino · Escova · Hidratação','/images/cabelo.webp',true,true),
('10000000-0000-4000-8000-000000000004','olhar-studio','Olhar Studio','sobrancelhas','Ipaumirim','Canaúna','Design · Henna · Cuidado com o olhar','/images/sobrancelhas.webp',true,true),
('10000000-0000-4000-8000-000000000005','atelier-cuidado','Ateliê do Cuidado','cabelo','Lavras da Mangabeira','Centro','Corte · Coloração · Tratamentos','/images/cabelo.webp',true,true)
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

COMMIT;
