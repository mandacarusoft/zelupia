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


-- Migration: 20261117005027_dashboards_auth_booking.sql
-- Dashboards, gestão e agenda. Rotas não substituem autorização no PostgreSQL.
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;
create table private.platform_admins (user_id uuid primary key references auth.users(id) on delete cascade, created_at timestamptz not null default now());
alter table private.platform_admins enable row level security;
revoke all on private.platform_admins from public, anon, authenticated;
create table private.audit_log (
 id bigint generated always as identity primary key, actor_id uuid references auth.users(id) on delete set null,
 action text not null, entity_id uuid, establishment_id uuid references public.establishments(id), created_at timestamptz not null default now()
);
alter table private.audit_log enable row level security;
revoke all on private.audit_log from public, anon, authenticated;
create index audit_created_idx on private.audit_log(created_at desc);
create table private.reschedule_requests (
 user_id uuid not null references auth.users(id) on delete cascade, request_key uuid not null,
 appointment_id uuid not null references public.calendar_entries(id), starts_at timestamptz not null,
 primary key(user_id,request_key)
);
alter table private.reschedule_requests enable row level security;
revoke all on private.reschedule_requests from public, anon, authenticated;

alter table public.establishments add column review_status text not null default 'pending' check (review_status in ('pending','approved','suspended'));
alter table public.establishments add column cancellation_notice_minutes integer not null default 120 check (cancellation_notice_minutes between 0 and 10080);
update public.establishments set review_status='approved' where published;
alter table public.establishments add constraint published_requires_approval check (not published or review_status='approved');
alter table public.calendar_entries add column cancellation_reason text check (char_length(cancellation_reason)<=500);

-- SECURITY DEFINER é limitado ao schema não exposto private: necessário para ler
-- privilégios protegidos e gravar agenda sem conceder escrita direta ao navegador.
-- Cada entrada valida auth.uid()/recurso; search_path vazio e EXECUTE explícito.
create function private.is_admin() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from private.platform_admins where user_id=auth.uid());
$$;
create function private.can_access(p_space uuid,p_write boolean default false) returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and (private.is_admin() or exists(select 1 from public.establishment_members where establishment_id=p_space and user_id=auth.uid() and (not p_write or permission in ('owner','manager'))));
$$;
create function public.my_access() returns table(is_admin boolean,establishment_id uuid,permission text)
language sql stable security invoker set search_path='' as $$
 select private.is_admin(),m.establishment_id,m.permission from (select 1) x left join public.establishment_members m on m.user_id=auth.uid() where auth.uid() is not null;
$$;
create function private.audit(p_action text,p_entity uuid,p_space uuid) returns void language sql volatile security definer set search_path='' as $$
 insert into private.audit_log(actor_id,action,entity_id,establishment_id) values(auth.uid(),p_action,p_entity,p_space);
$$;

-- Gestores leem também seus itens inativos/rascunhos; clientes mantêm acesso próprio.
create policy admin_establishments_read on public.establishments for select to authenticated using (private.is_admin());
create policy manager_professionals_read on public.professionals for select to authenticated using (private.can_access(establishment_id));
create policy manager_services_read on public.services for select to authenticated using (private.can_access(establishment_id));
create policy manager_assignments_read on public.professional_services for select to authenticated using (private.can_access(establishment_id));
create policy manager_weekly_read on public.weekly_availability for select to authenticated using (private.can_access(establishment_id));
create policy admin_categories_read on public.categories for select to authenticated using (private.is_admin());
create policy admin_calendar_read on public.calendar_entries for select to authenticated using (private.is_admin());
-- Escritas administrativas passam por RPCs validadas/auditadas; nenhuma concessão
-- de INSERT/UPDATE/DELETE em membros, catálogo ou agenda pelo cliente.
revoke update on public.establishments from authenticated;
revoke update(name,description,city,state_code,neighborhood,timezone,image_path,published) on public.establishments from authenticated;

create function private.create_space(p_name text,p_category text,p_city text,p_neighborhood text) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_id uuid:=gen_random_uuid();
begin
 if auth.uid() is null then raise exception 'Entre na sua conta para cadastrar um espaço.' using errcode='42501'; end if;
 if not exists(select 1 from public.profiles where id=auth.uid()) then raise exception 'Complete seu perfil antes de cadastrar o espaço.' using errcode='22023'; end if;
 if not exists(select 1 from public.categories where id=p_category and active) then raise exception 'Categoria inválida.' using errcode='22023'; end if;
 if (select count(*) from public.establishment_members where user_id=auth.uid() and permission='owner')>=10 then raise exception 'Limite de espaços por conta atingido.' using errcode='22023'; end if;
 insert into public.establishments(id,slug,name,category_id,city,neighborhood) values(v_id,'espaco-'||v_id::text,btrim(p_name),p_category,btrim(p_city),btrim(p_neighborhood));
 insert into public.establishment_members(establishment_id,user_id,permission) values(v_id,auth.uid(),'owner');
 perform private.audit('space.created',v_id,v_id);
 return v_id;
end; $$;
create function public.create_space(p_name text,p_category text,p_city text,p_neighborhood text) returns uuid language sql security invoker set search_path='' as $$select private.create_space(p_name,p_category,p_city,p_neighborhood);$$;

create function private.save_space(p_id uuid,p_name text,p_description text,p_category text,p_city text,p_neighborhood text,p_timezone text,p_notice integer) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not private.can_access(p_id,true) then raise exception 'Você não pode editar este espaço.' using errcode='42501'; end if;
 if not exists(select 1 from public.categories where id=p_category and active) then raise exception 'Categoria inválida.' using errcode='22023'; end if;
 update public.establishments set name=btrim(p_name),description=p_description,category_id=p_category,city=btrim(p_city),neighborhood=btrim(p_neighborhood),timezone=p_timezone,cancellation_notice_minutes=p_notice where id=p_id;
 perform private.audit('space.updated',p_id,p_id);
end; $$;
create function public.save_space(p_id uuid,p_name text,p_description text,p_category text,p_city text,p_neighborhood text,p_timezone text,p_notice integer) returns void language sql security invoker set search_path='' as $$select private.save_space(p_id,p_name,p_description,p_category,p_city,p_neighborhood,p_timezone,p_notice);$$;

create function private.review_space(p_id uuid,p_status text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode='42501'; end if;
 if p_status not in ('pending','approved','suspended') then raise exception 'Situação inválida.' using errcode='22023'; end if;
 update public.establishments set review_status=p_status,published=(p_status='approved') where id=p_id;
 if not found then raise exception 'Espaço não encontrado.' using errcode='22023'; end if;
 perform private.audit('space.'||p_status,p_id,p_id);
end; $$;
create function public.review_space(p_id uuid,p_status text) returns void language sql security invoker set search_path='' as $$select private.review_space(p_id,p_status);$$;

create function private.save_service(p_space uuid,p_id uuid,p_name text,p_category text,p_price integer,p_duration integer,p_buffer integer,p_active boolean) returns uuid language plpgsql security definer set search_path='' as $$
declare v_id uuid:=coalesce(p_id,gen_random_uuid());
begin
 if not private.can_access(p_space,true) then raise exception 'Sem permissão para gerenciar serviços.' using errcode='42501'; end if;
 if not exists(select 1 from public.categories where id=p_category and active) then raise exception 'Categoria inválida.' using errcode='22023'; end if;
 if p_id is null then
  insert into public.services(id,establishment_id,name,category_id,price_cents,duration_minutes,buffer_minutes,active) values(v_id,p_space,btrim(p_name),p_category,p_price,p_duration,p_buffer,p_active);
 else
  update public.services set name=btrim(p_name),category_id=p_category,price_cents=p_price,duration_minutes=p_duration,buffer_minutes=p_buffer,active=p_active where id=p_id and establishment_id=p_space;
  if not found then raise exception 'Serviço não encontrado neste espaço.' using errcode='22023'; end if;
 end if;
 perform private.audit('service.saved',v_id,p_space); return v_id;
end; $$;
create function public.save_service(p_space uuid,p_id uuid,p_name text,p_category text,p_price integer,p_duration integer,p_buffer integer,p_active boolean) returns uuid language sql security invoker set search_path='' as $$select private.save_service(p_space,p_id,p_name,p_category,p_price,p_duration,p_buffer,p_active);$$;

create function private.save_professional(p_space uuid,p_id uuid,p_name text,p_bio text,p_active boolean,p_services uuid[]) returns uuid language plpgsql security definer set search_path='' as $$
declare v_id uuid:=coalesce(p_id,gen_random_uuid()); v_service uuid;
begin
 if not private.can_access(p_space,true) then raise exception 'Sem permissão para gerenciar profissionais.' using errcode='42501'; end if;
 if coalesce(array_length(p_services,1),0)>100 then raise exception 'Muitos serviços.' using errcode='22023'; end if;
 if p_id is null then insert into public.professionals(id,establishment_id,display_name,bio,active) values(v_id,p_space,btrim(p_name),p_bio,p_active);
 else
  perform 1 from public.professionals where id=p_id and establishment_id=p_space for update;
  if not found then raise exception 'Profissional não encontrado neste espaço.' using errcode='22023'; end if;
  update public.professionals set display_name=btrim(p_name),bio=p_bio,active=p_active where id=p_id;
 end if;
 -- Inativar vínculos usados no histórico exigiria quebrar FK. Preservar vínculos
 -- históricos e desabilitar novas reservas pelo serviço/profissional inativo.
 if exists(select 1 from public.professional_services ps where ps.professional_id=v_id and not(ps.service_id=any(coalesce(p_services,'{}'::uuid[]))) and exists(select 1 from public.calendar_entries ce where ce.professional_id=v_id and ce.service_id=ps.service_id)) then
  raise exception 'Um serviço com histórico não pode ser desvinculado. Inative o serviço quando necessário.' using errcode='22023';
 end if;
 delete from public.professional_services where professional_id=v_id and not(service_id=any(coalesce(p_services,'{}'::uuid[])));
 foreach v_service in array coalesce(p_services,'{}'::uuid[]) loop
  if not exists(select 1 from public.services where id=v_service and establishment_id=p_space) then raise exception 'Serviço incompatível com este espaço.' using errcode='22023'; end if;
  insert into public.professional_services(professional_id,service_id,establishment_id) values(v_id,v_service,p_space) on conflict do nothing;
 end loop;
 perform private.audit('professional.saved',v_id,p_space); return v_id;
end; $$;
create function public.save_professional(p_space uuid,p_id uuid,p_name text,p_bio text,p_active boolean,p_services uuid[]) returns uuid language sql security invoker set search_path='' as $$select private.save_professional(p_space,p_id,p_name,p_bio,p_active,p_services);$$;

create function private.save_hours(p_professional uuid,p_id uuid,p_weekday integer,p_start integer,p_end integer,p_remove boolean default false) returns uuid language plpgsql security definer set search_path='' as $$
declare v_space uuid; v_id uuid:=coalesce(p_id,gen_random_uuid());
begin
 select establishment_id into v_space from public.professionals where id=p_professional for update;
 if not private.can_access(v_space,true) then raise exception 'Sem permissão para alterar horários.' using errcode='42501'; end if;
 if p_id is not null and not exists(select 1 from public.weekly_availability where id=p_id and professional_id=p_professional) then raise exception 'Período não encontrado.' using errcode='22023'; end if;
 if p_remove then delete from public.weekly_availability where id=p_id and professional_id=p_professional;
 else
  insert into public.weekly_availability(id,establishment_id,professional_id,weekday,start_minute,end_minute) values(v_id,v_space,p_professional,p_weekday,p_start,p_end)
  on conflict(id) do update set weekday=excluded.weekday,start_minute=excluded.start_minute,end_minute=excluded.end_minute;
 end if;
 perform private.audit('hours.updated',v_id,v_space); return v_id;
end; $$;
create function public.save_hours(p_professional uuid,p_id uuid,p_weekday integer,p_start integer,p_end integer,p_remove boolean default false) returns uuid language sql security invoker set search_path='' as $$select private.save_hours(p_professional,p_id,p_weekday,p_start,p_end,p_remove);$$;

-- Somente horários públicos livres; nunca retornar identidade de clientes.
create function private.available_slots(p_professional uuid,p_service uuid,p_day date,p_ignore uuid default null)
returns table(starts_at timestamptz,ends_at timestamptz) language sql stable security definer set search_path='' as $$
 with valid as (
  select p.id,e.timezone,(s.duration_minutes+s.buffer_minutes) as minutes
  from public.professionals p join public.establishments e on e.id=p.establishment_id
  join public.professional_services ps on ps.professional_id=p.id and ps.establishment_id=e.id
  join public.services s on s.id=ps.service_id and s.establishment_id=e.id
  where p.id=p_professional and s.id=p_service and p.active and s.active and e.published and e.review_status='approved'
   and p_day between (now() at time zone e.timezone)::date and (now() at time zone e.timezone)::date+60
 ), candidates as (
  select ((p_day::timestamp+make_interval(mins=>g.minute)) at time zone v.timezone) as starts_at,
   ((p_day::timestamp+make_interval(mins=>g.minute+v.minutes)) at time zone v.timezone) as ends_at
  from valid v join public.weekly_availability w on w.professional_id=v.id and w.weekday=extract(dow from p_day)::integer
  cross join lateral generate_series(w.start_minute,w.end_minute-v.minutes,15) as g(minute)
 )
 select distinct c.starts_at,c.ends_at from candidates c where c.starts_at>=now()+interval '15 minutes'
 and not exists(select 1 from public.calendar_entries ce where ce.professional_id=p_professional and ce.status='confirmed' and (p_ignore is null or ce.id<>p_ignore) and tstzrange(ce.starts_at,ce.ends_at,'[)')&&tstzrange(c.starts_at,c.ends_at,'[)')) order by 1;
$$;
create function public.available_slots(p_professional uuid,p_service uuid,p_day date) returns table(starts_at timestamptz,ends_at timestamptz) language sql stable security invoker set search_path='' as $$select * from private.available_slots(p_professional,p_service,p_day,null);$$;

create function private.book_appointment(p_professional uuid,p_service uuid,p_starts_at timestamptz,p_key uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare v_prof public.professionals; v_service public.services; v_space public.establishments; v_existing public.calendar_entries; v_end timestamptz; v_id uuid;
begin
 if auth.uid() is null then raise exception 'Entre na sua conta para agendar.' using errcode='42501'; end if;
 if p_key is null or p_starts_at is null then raise exception 'Dados de agendamento incompletos.' using errcode='22023'; end if;
 if not exists(select 1 from public.profiles where id=auth.uid()) then raise exception 'Complete seu perfil antes de agendar.' using errcode='22023'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text||p_key::text,0));
 select * into v_existing from public.calendar_entries where customer_id=auth.uid() and idempotency_key=p_key;
 if found then
  if v_existing.professional_id<>p_professional or v_existing.service_id<>p_service or v_existing.starts_at<>p_starts_at then raise exception 'Esta solicitação já foi usada para outra reserva.' using errcode='22023'; end if;
  return v_existing.id;
 end if;
 select * into v_prof from public.professionals where id=p_professional for update;
 if not found then raise exception 'Profissional indisponível.' using errcode='22023'; end if;
 select * into v_service from public.services where id=p_service and establishment_id=v_prof.establishment_id for share;
 if not found then raise exception 'Serviço incompatível.' using errcode='22023'; end if;
 select * into v_space from public.establishments where id=v_prof.establishment_id for share;
 select a.ends_at into v_end from private.available_slots(p_professional,p_service,(p_starts_at at time zone v_space.timezone)::date) a where a.starts_at=p_starts_at;
 if v_end is null then raise exception 'Esse horário não está mais disponível. Escolha outro.' using errcode='22023'; end if;
 insert into public.calendar_entries(establishment_id,professional_id,kind,customer_id,service_id,starts_at,ends_at,service_name_snapshot,price_cents_snapshot,duration_minutes_snapshot,buffer_minutes_snapshot,idempotency_key)
 values(v_space.id,p_professional,'appointment',auth.uid(),p_service,p_starts_at,v_end,v_service.name,v_service.price_cents,v_service.duration_minutes,v_service.buffer_minutes,p_key) returning id into v_id;
 perform private.audit('appointment.booked',v_id,v_space.id); return v_id;
exception when exclusion_violation then raise exception 'Outra pessoa acabou de reservar esse horário. Escolha outro.' using errcode='22023';
end; $$;
create function public.book_appointment(p_professional uuid,p_service uuid,p_starts_at timestamptz,p_key uuid) returns uuid language sql security invoker set search_path='' as $$select private.book_appointment(p_professional,p_service,p_starts_at,p_key);$$;

create function private.change_appointment(p_id uuid,p_status text,p_reason text default '') returns void language plpgsql security definer set search_path='' as $$
declare v public.calendar_entries; v_notice integer; v_manager boolean;
begin
 if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode='42501'; end if;
 select * into v from public.calendar_entries where id=p_id for update;
 v_manager:=private.can_access(v.establishment_id,true);
 if v.id is null or (v.customer_id is distinct from auth.uid() and not v_manager) then raise exception 'Agendamento não autorizado.' using errcode='42501'; end if;
 if p_status not in ('cancelled','completed') or (p_status='completed' and not v_manager) then raise exception 'Alteração não permitida.' using errcode='42501'; end if;
 if v.status=p_status then return; end if;
 if v.status<>'confirmed' then raise exception 'Este atendimento já foi finalizado.' using errcode='22023'; end if;
 if p_status='completed' and (v.kind<>'appointment' or v.ends_at>now()) then raise exception 'Conclua o atendimento somente após o horário final.' using errcode='22023'; end if;
 select cancellation_notice_minutes into v_notice from public.establishments where id=v.establishment_id;
 if p_status='cancelled' and not v_manager and v.starts_at<now()+make_interval(mins=>v_notice) then raise exception 'O prazo de cancelamento online terminou. Entre em contato com o espaço.' using errcode='22023'; end if;
 update public.calendar_entries set status=p_status,cancellation_reason=case when p_status='cancelled' then left(p_reason,500) else null end where id=p_id;
 perform private.audit('appointment.'||p_status,p_id,v.establishment_id);
end; $$;
create function public.change_appointment(p_id uuid,p_status text,p_reason text default '') returns void language sql security invoker set search_path='' as $$select private.change_appointment(p_id,p_status,p_reason);$$;

create function private.create_block(p_professional uuid,p_starts_at timestamptz,p_ends_at timestamptz) returns uuid language plpgsql security definer set search_path='' as $$
declare v_space uuid; v_id uuid;
begin
 select establishment_id into v_space from public.professionals where id=p_professional for update;
 if not private.can_access(v_space,true) then raise exception 'Sem permissão para bloquear esta agenda.' using errcode='42501'; end if;
 if p_starts_at is null or p_ends_at is null or p_starts_at<now() or p_ends_at>p_starts_at+interval '31 days' then raise exception 'Período de bloqueio inválido (máximo 31 dias).' using errcode='22023'; end if;
 insert into public.calendar_entries(establishment_id,professional_id,kind,starts_at,ends_at) values(v_space,p_professional,'block',p_starts_at,p_ends_at) returning id into v_id;
 perform private.audit('calendar.blocked',v_id,v_space); return v_id;
exception when exclusion_violation then raise exception 'O período possui uma reserva ou bloqueio. Cancele o conflito antes de bloquear.' using errcode='22023';
end; $$;
create function public.create_block(p_professional uuid,p_starts_at timestamptz,p_ends_at timestamptz) returns uuid language sql security invoker set search_path='' as $$select private.create_block(p_professional,p_starts_at,p_ends_at);$$;

create function private.reschedule_appointment(p_id uuid,p_starts_at timestamptz,p_key uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare v public.calendar_entries; v_old private.reschedule_requests; v_space public.establishments; v_end timestamptz;
begin
 if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode='42501'; end if;
 if p_key is null or p_starts_at is null then raise exception 'Solicitação incompleta.' using errcode='22023'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text||p_key::text,0));
 select * into v_old from private.reschedule_requests where user_id=auth.uid() and request_key=p_key;
 if found then
  if v_old.appointment_id<>p_id or v_old.starts_at<>p_starts_at then raise exception 'Solicitação já utilizada.' using errcode='22023'; end if;
  return p_id;
 end if;
 select * into v from public.calendar_entries where id=p_id for update;
 if v.id is null or (v.customer_id is distinct from auth.uid() and not private.can_access(v.establishment_id,true)) then raise exception 'Agendamento não autorizado.' using errcode='42501'; end if;
 if v.kind<>'appointment' or v.status<>'confirmed' then raise exception 'Esta reserva não pode ser remarcada.' using errcode='22023'; end if;
 perform 1 from public.professionals where id=v.professional_id for update;
 select * into v_space from public.establishments where id=v.establishment_id for share;
 if not private.can_access(v.establishment_id,true) and v.starts_at<now()+make_interval(mins=>v_space.cancellation_notice_minutes) then raise exception 'O prazo de remarcação online terminou.' using errcode='22023'; end if;
 select a.ends_at into v_end from private.available_slots(v.professional_id,v.service_id,(p_starts_at at time zone v_space.timezone)::date,v.id) a where a.starts_at=p_starts_at;
 if v_end is null then raise exception 'Horário indisponível.' using errcode='22023'; end if;
 -- Revalidar serviço e atualizar snapshots com os valores atuais, informados antes da confirmação.
 update public.calendar_entries ce set starts_at=p_starts_at,ends_at=v_end,service_name_snapshot=s.name,price_cents_snapshot=s.price_cents,duration_minutes_snapshot=s.duration_minutes,buffer_minutes_snapshot=s.buffer_minutes
 from public.services s where ce.id=p_id and s.id=v.service_id;
 insert into private.reschedule_requests values(auth.uid(),p_key,p_id,p_starts_at);
 perform private.audit('appointment.rescheduled',p_id,v.establishment_id); return p_id;
exception when exclusion_violation then raise exception 'Esse horário acabou de ser ocupado.' using errcode='22023';
end; $$;
create function public.reschedule_appointment(p_id uuid,p_starts_at timestamptz,p_key uuid) returns uuid language sql security invoker set search_path='' as $$select private.reschedule_appointment(p_id,p_starts_at,p_key);$$;

create function private.list_appointments(p_scope text,p_space uuid,p_from date,p_to date,p_status text,p_limit integer,p_offset integer)
returns table(id uuid,establishment_id uuid,space_name text,professional_id uuid,professional_name text,customer_name text,customer_phone text,service_id uuid,service_name text,price_cents integer,starts_at timestamptz,ends_at timestamptz,status text,kind text,timezone text,total_count bigint)
language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or p_scope not in ('admin','space','customer') or (p_scope='admin' and not private.is_admin()) or (p_scope='space' and not private.can_access(p_space)) then raise exception 'Agenda não autorizada.' using errcode='42501'; end if;
 if p_from is null or p_to is null or p_to<p_from or p_to-p_from>366 then raise exception 'Selecione um período de até 366 dias.' using errcode='22023'; end if;
 return query select ce.id,ce.establishment_id,e.name,ce.professional_id,p.display_name,coalesce(pr.display_name,'Cliente'),pr.phone,ce.service_id,ce.service_name_snapshot,ce.price_cents_snapshot,ce.starts_at,ce.ends_at,ce.status,ce.kind,e.timezone,count(*) over()
 from public.calendar_entries ce join public.establishments e on e.id=ce.establishment_id join public.professionals p on p.id=ce.professional_id left join public.profiles pr on pr.id=ce.customer_id
 where (p_scope='admin' or (p_scope='space' and ce.establishment_id=p_space) or (p_scope='customer' and ce.customer_id=auth.uid()))
 and (ce.starts_at at time zone e.timezone)::date between p_from and p_to
 and (coalesce(p_status,'')='' or ce.status=p_status)
 order by ce.starts_at desc,ce.id limit least(greatest(p_limit,1),50) offset least(greatest(p_offset,0),10000);
end; $$;
create function public.list_appointments(p_scope text,p_space uuid,p_from date,p_to date,p_status text default '',p_limit integer default 20,p_offset integer default 0)
returns table(id uuid,establishment_id uuid,space_name text,professional_id uuid,professional_name text,customer_name text,customer_phone text,service_id uuid,service_name text,price_cents integer,starts_at timestamptz,ends_at timestamptz,status text,kind text,timezone text,total_count bigint)
language sql stable security invoker set search_path='' as $$select * from private.list_appointments(p_scope,p_space,p_from,p_to,p_status,p_limit,p_offset);$$;

create function private.dashboard_metrics(p_space uuid,p_from date,p_to date) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_result jsonb;
begin
 if (p_space is null and not private.is_admin()) or (p_space is not null and not private.can_access(p_space)) then raise exception 'Painel não autorizado.' using errcode='42501'; end if;
 if p_from is null or p_to is null or p_to<p_from or p_to-p_from>366 then raise exception 'Período inválido.' using errcode='22023'; end if;
 with period as(select ce.* from public.calendar_entries ce join public.establishments e on e.id=ce.establishment_id where (p_space is null or ce.establishment_id=p_space) and ce.kind='appointment' and (ce.starts_at at time zone e.timezone)::date between p_from and p_to)
 select jsonb_build_object(
 'spaces',(select count(*) from public.establishments where p_space is null or id=p_space),
 'pending_spaces',(select count(*) from public.establishments where review_status='pending' and (p_space is null or id=p_space)),
 'customers',case when p_space is null then (select count(*) from public.profiles) else (select count(distinct customer_id) from period) end,
 'services',(select count(*) from public.services where active and (p_space is null or establishment_id=p_space)),
 'professionals',(select count(*) from public.professionals where active and (p_space is null or establishment_id=p_space)),
 'appointments',count(*),'confirmed',count(*) filter(where status='confirmed'),'completed',count(*) filter(where status='completed'),'cancelled',count(*) filter(where status='cancelled'),
 'booked_cents',coalesce(sum(price_cents_snapshot) filter(where status in ('confirmed','completed')),0),'completed_cents',coalesce(sum(price_cents_snapshot) filter(where status='completed'),0),
 'daily',(select coalesce(jsonb_agg(jsonb_build_object('date',d.day::date,'count',(select count(*) from period pp join public.establishments ee on ee.id=pp.establishment_id where (pp.starts_at at time zone ee.timezone)::date=d.day::date)) order by d.day),'[]'::jsonb) from generate_series(p_from::timestamp,p_to::timestamp,interval '1 day') d(day))) into v_result from period;
 return v_result;
end; $$;
create function public.dashboard_metrics(p_space uuid,p_from date,p_to date) returns jsonb language sql stable security invoker set search_path='' as $$select private.dashboard_metrics(p_space,p_from,p_to);$$;

create function private.admin_customers(p_query text,p_limit integer,p_offset integer)
returns table(id uuid,display_name text,email text,phone text,created_at timestamptz,appointments bigint,total_count bigint)
language plpgsql stable security definer set search_path='' as $$
begin
 if not private.is_admin() then raise exception 'Acesso exclusivo da administração.' using errcode='42501'; end if;
 return query select pr.id,pr.display_name,u.email::text,pr.phone,pr.created_at,(select count(*) from public.calendar_entries ce where ce.customer_id=pr.id),count(*) over()
 from public.profiles pr join auth.users u on u.id=pr.id where coalesce(p_query,'')='' or position(lower(left(p_query,120)) in lower(pr.display_name||' '||coalesce(u.email,'')))>0
 order by pr.created_at desc,pr.id limit least(greatest(p_limit,1),50) offset least(greatest(p_offset,0),10000);
end; $$;
create function public.admin_customers(p_query text default '',p_limit integer default 20,p_offset integer default 0)
returns table(id uuid,display_name text,email text,phone text,created_at timestamptz,appointments bigint,total_count bigint)
language sql stable security invoker set search_path='' as $$select * from private.admin_customers(p_query,p_limit,p_offset);$$;

create function private.audit_events(p_limit integer,p_offset integer) returns table(id bigint,action text,actor_name text,space_name text,created_at timestamptz,total_count bigint) language plpgsql stable security definer set search_path='' as $$
begin
 if not private.is_admin() then raise exception 'Acesso exclusivo da administração.' using errcode='42501'; end if;
 return query select a.id,a.action,coalesce(p.display_name,'Sistema'),e.name,a.created_at,count(*) over() from private.audit_log a left join public.profiles p on p.id=a.actor_id left join public.establishments e on e.id=a.establishment_id order by a.id desc limit least(greatest(p_limit,1),50) offset least(greatest(p_offset,0),10000);
end; $$;
create function public.audit_events(p_limit integer default 20,p_offset integer default 0) returns table(id bigint,action text,actor_name text,space_name text,created_at timestamptz,total_count bigint) language sql stable security invoker set search_path='' as $$select * from private.audit_events(p_limit,p_offset);$$;

create function private.space_members(p_space uuid) returns table(user_id uuid,display_name text,email text,permission text) language plpgsql stable security definer set search_path='' as $$
begin
 if not private.can_access(p_space,true) then raise exception 'Acesso não autorizado.' using errcode='42501'; end if;
 return query select m.user_id,p.display_name,u.email::text,m.permission from public.establishment_members m join auth.users u on u.id=m.user_id left join public.profiles p on p.id=m.user_id where m.establishment_id=p_space order by m.created_at limit 100;
end; $$;
create function public.space_members(p_space uuid) returns table(user_id uuid,display_name text,email text,permission text) language sql stable security invoker set search_path='' as $$select * from private.space_members(p_space);$$;

create function private.manage_member(p_space uuid,p_email text,p_permission text,p_remove boolean default false) returns void language plpgsql security definer set search_path='' as $$
declare v_user uuid;
begin
 if not private.is_admin() and not exists(select 1 from public.establishment_members where establishment_id=p_space and user_id=auth.uid() and permission='owner') then raise exception 'Somente o proprietário pode gerenciar acessos.' using errcode='42501'; end if;
 if p_permission not in ('manager','viewer') then raise exception 'Permissão inválida.' using errcode='22023'; end if;
 select id into v_user from auth.users where lower(email)=lower(btrim(p_email));
 if v_user is null then raise exception 'A pessoa precisa criar uma conta na Zelupia antes de receber acesso.' using errcode='22023'; end if;
 perform 1 from public.establishments where id=p_space for update;
 if exists(select 1 from public.establishment_members where establishment_id=p_space and user_id=v_user and permission='owner') then raise exception 'O proprietário não pode ser alterado por este formulário.' using errcode='22023'; end if;
 if p_remove then delete from public.establishment_members where establishment_id=p_space and user_id=v_user;
 else insert into public.establishment_members(establishment_id,user_id,permission) values(p_space,v_user,p_permission) on conflict(establishment_id,user_id) do update set permission=excluded.permission; end if;
 perform private.audit('member.updated',v_user,p_space);
end; $$;
create function public.manage_member(p_space uuid,p_email text,p_permission text,p_remove boolean default false) returns void language sql security invoker set search_path='' as $$select private.manage_member(p_space,p_email,p_permission,p_remove);$$;

-- Nenhuma função ganha EXECUTE implicitamente. Listas explícitas evitam expor
-- helpers internos como audit() ou a variante de slots com ignore de agendamento.
revoke all on all functions in schema private from public,anon,authenticated;
grant execute on function private.is_admin(),private.can_access(uuid,boolean) to authenticated;
grant execute on function private.create_space(text,text,text,text),private.save_space(uuid,text,text,text,text,text,text,integer),private.review_space(uuid,text),private.save_service(uuid,uuid,text,text,integer,integer,integer,boolean),private.save_professional(uuid,uuid,text,text,boolean,uuid[]),private.save_hours(uuid,uuid,integer,integer,integer,boolean),private.book_appointment(uuid,uuid,timestamptz,uuid),private.change_appointment(uuid,text,text),private.create_block(uuid,timestamptz,timestamptz),private.reschedule_appointment(uuid,timestamptz,uuid),private.list_appointments(text,uuid,date,date,text,integer,integer),private.dashboard_metrics(uuid,date,date),private.admin_customers(text,integer,integer),private.audit_events(integer,integer),private.space_members(uuid),private.manage_member(uuid,text,text,boolean) to authenticated;
-- Wrapper public de slots executa como invoker; privado com ignore não é concedido.
-- Implementação dedicada sem ignore limita o contrato anônimo.
create function private.public_slots(p_professional uuid,p_service uuid,p_day date) returns table(starts_at timestamptz,ends_at timestamptz) language sql stable security definer set search_path='' as $$select * from private.available_slots(p_professional,p_service,p_day,null);$$;
revoke all on function private.public_slots(uuid,uuid,date) from public;
grant usage on schema private to anon;
grant execute on function private.public_slots(uuid,uuid,date) to anon,authenticated;
create or replace function public.available_slots(p_professional uuid,p_service uuid,p_day date) returns table(starts_at timestamptz,ends_at timestamptz) language sql stable security invoker set search_path='' as $$select * from private.public_slots(p_professional,p_service,p_day);$$;

revoke all on function public.my_access(),public.create_space(text,text,text,text),public.save_space(uuid,text,text,text,text,text,text,integer),public.review_space(uuid,text),public.save_service(uuid,uuid,text,text,integer,integer,integer,boolean),public.save_professional(uuid,uuid,text,text,boolean,uuid[]),public.save_hours(uuid,uuid,integer,integer,integer,boolean),public.book_appointment(uuid,uuid,timestamptz,uuid),public.change_appointment(uuid,text,text),public.create_block(uuid,timestamptz,timestamptz),public.reschedule_appointment(uuid,timestamptz,uuid),public.list_appointments(text,uuid,date,date,text,integer,integer),public.dashboard_metrics(uuid,date,date),public.admin_customers(text,integer,integer),public.audit_events(integer,integer),public.space_members(uuid),public.manage_member(uuid,text,text,boolean),public.available_slots(uuid,uuid,date) from public,anon,authenticated;
grant execute on function public.my_access(),public.create_space(text,text,text,text),public.save_space(uuid,text,text,text,text,text,text,integer),public.review_space(uuid,text),public.save_service(uuid,uuid,text,text,integer,integer,integer,boolean),public.save_professional(uuid,uuid,text,text,boolean,uuid[]),public.save_hours(uuid,uuid,integer,integer,integer,boolean),public.book_appointment(uuid,uuid,timestamptz,uuid),public.change_appointment(uuid,text,text),public.create_block(uuid,timestamptz,timestamptz),public.reschedule_appointment(uuid,timestamptz,uuid),public.list_appointments(text,uuid,date,date,text,integer,integer),public.dashboard_metrics(uuid,date,date),public.admin_customers(text,integer,integer),public.audit_events(integer,integer),public.space_members(uuid),public.manage_member(uuid,text,text,boolean) to authenticated;
grant execute on function public.available_slots(uuid,uuid,date) to anon,authenticated;


-- Migration: 20261117010107_dashboard_safety.sql
-- Confirmação explícita do preço/duração apresentados. Valores recebidos não são
-- usados para calcular a reserva: apenas comparados ao catálogo sob lock.
drop function public.book_appointment(uuid,uuid,timestamptz,uuid);
drop function public.reschedule_appointment(uuid,timestamptz,uuid);
revoke execute on function private.book_appointment(uuid,uuid,timestamptz,uuid),private.reschedule_appointment(uuid,timestamptz,uuid) from authenticated;
create function private.book_checked(p_professional uuid,p_service uuid,p_starts_at timestamptz,p_key uuid,p_expected_price integer,p_expected_duration integer) returns uuid language plpgsql security definer set search_path='' as $$
declare s public.services;
begin
 if auth.uid() is null or p_key is null then raise exception 'Entre na sua conta para agendar.' using errcode='42501'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text||p_key::text,0));
 if exists(select 1 from public.calendar_entries where customer_id=auth.uid() and idempotency_key=p_key) then return private.book_appointment(p_professional,p_service,p_starts_at,p_key); end if;
 perform 1 from public.professionals where id=p_professional for update;
 select * into s from public.services where id=p_service for share;
 if s.id is null or p_expected_price is distinct from s.price_cents or p_expected_duration is distinct from s.duration_minutes+s.buffer_minutes then raise exception 'O preço ou a duração mudou. Atualize os serviços antes de confirmar.' using errcode='22023'; end if;
 return private.book_appointment(p_professional,p_service,p_starts_at,p_key);
end; $$;
create function public.book_appointment(p_professional uuid,p_service uuid,p_starts_at timestamptz,p_key uuid,p_expected_price integer,p_expected_duration integer) returns uuid language sql security invoker set search_path='' as $$select private.book_checked(p_professional,p_service,p_starts_at,p_key,p_expected_price,p_expected_duration);$$;

create function private.reschedule_checked(p_id uuid,p_starts_at timestamptz,p_key uuid,p_expected_price integer,p_expected_duration integer) returns uuid language plpgsql security definer set search_path='' as $$
declare v public.calendar_entries; s public.services;
begin
 if auth.uid() is null or p_key is null then raise exception 'Entre na sua conta.' using errcode='42501'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text||p_key::text,0));
 if exists(select 1 from private.reschedule_requests where user_id=auth.uid() and request_key=p_key) then return private.reschedule_appointment(p_id,p_starts_at,p_key); end if;
 select * into v from public.calendar_entries where id=p_id for update;
 if v.id is null or (v.customer_id is distinct from auth.uid() and not private.can_access(v.establishment_id,true)) then raise exception 'Agendamento não autorizado.' using errcode='42501'; end if;
 perform 1 from public.professionals where id=v.professional_id for update;
 select * into s from public.services where id=v.service_id for share;
 if p_expected_price is distinct from s.price_cents or p_expected_duration is distinct from s.duration_minutes+s.buffer_minutes then raise exception 'O preço ou a duração mudou. Atualize antes de remarcar.' using errcode='22023'; end if;
 return private.reschedule_appointment(p_id,p_starts_at,p_key);
end; $$;
create function public.reschedule_appointment(p_id uuid,p_starts_at timestamptz,p_key uuid,p_expected_price integer,p_expected_duration integer) returns uuid language sql security invoker set search_path='' as $$select private.reschedule_checked(p_id,p_starts_at,p_key,p_expected_price,p_expected_duration);$$;

create function private.block_local(p_professional uuid,p_start timestamp,p_end timestamp) returns uuid language plpgsql security definer set search_path='' as $$
declare v_timezone text; v_space uuid;
begin
 select e.timezone,e.id into v_timezone,v_space from public.professionals p join public.establishments e on e.id=p.establishment_id where p.id=p_professional;
 if not private.can_access(v_space,true) then raise exception 'Bloqueio não autorizado.' using errcode='42501'; end if;
 return private.create_block(p_professional,p_start at time zone v_timezone,p_end at time zone v_timezone);
end; $$;
create function public.block_local(p_professional uuid,p_start timestamp,p_end timestamp) returns uuid language sql security invoker set search_path='' as $$select private.block_local(p_professional,p_start,p_end);$$;

create function private.save_category(p_id text,p_name text,p_description text,p_order integer,p_active boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if not private.is_admin() then raise exception 'Somente a Zelupia pode gerenciar categorias.' using errcode='42501'; end if;
 if char_length(p_description)>250 or p_order not between 0 and 1000 then raise exception 'Descrição ou ordenação inválida.' using errcode='22023'; end if;
 insert into public.categories(id,name,description,display_order,active) values(p_id,btrim(p_name),p_description,p_order,p_active)
 on conflict(id) do update set name=excluded.name,description=excluded.description,display_order=excluded.display_order,active=excluded.active;
 perform private.audit('category.saved',null,null);
end; $$;
create function public.save_category(p_id text,p_name text,p_description text,p_order integer,p_active boolean) returns void language sql security invoker set search_path='' as $$select private.save_category(p_id,p_name,p_description,p_order,p_active);$$;
revoke all on function private.book_checked(uuid,uuid,timestamptz,uuid,integer,integer),private.reschedule_checked(uuid,timestamptz,uuid,integer,integer),private.block_local(uuid,timestamp,timestamp),private.save_category(text,text,text,integer,boolean) from public,anon,authenticated;
revoke all on function public.book_appointment(uuid,uuid,timestamptz,uuid,integer,integer),public.reschedule_appointment(uuid,timestamptz,uuid,integer,integer),public.block_local(uuid,timestamp,timestamp),public.save_category(text,text,text,integer,boolean) from public,anon,authenticated;
grant execute on function private.book_checked(uuid,uuid,timestamptz,uuid,integer,integer),private.reschedule_checked(uuid,timestamptz,uuid,integer,integer),private.block_local(uuid,timestamp,timestamp),private.save_category(text,text,text,integer,boolean) to authenticated;
grant execute on function public.book_appointment(uuid,uuid,timestamptz,uuid,integer,integer),public.reschedule_appointment(uuid,timestamptz,uuid,integer,integer),public.block_local(uuid,timestamp,timestamp),public.save_category(text,text,text,integer,boolean) to authenticated;


-- Migration: 20261117011911_catalog_cities.sql
create function public.catalog_cities() returns table(city text,state_code text)
language sql stable security invoker set search_path='' as $$
 select distinct e.city,e.state_code from public.establishments e where e.published and e.review_status='approved' order by e.city,e.state_code limit 100;
$$;
revoke all on function public.catalog_cities() from public;
grant execute on function public.catalog_cities() to anon,authenticated;


-- Migration: 20261120120000_profile_on_signup.sql
-- Perfil criado pelo próprio banco ao cadastrar o usuário no Auth.
-- Antes o navegador inseria o perfil logo após o signUp, o que falhava quando a
-- confirmação de e-mail está ativa (sem sessão) e perdia o telefone informado.
-- Dados vêm de raw_user_meta_data (options.data do signUp) e são saneados aqui.
create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_name text := btrim(coalesce(new.raw_user_meta_data ->> 'display_name', ''));
  v_phone text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'phone', '')), '');
begin
  if v_name = '' then v_name := split_part(coalesce(new.email, ''), '@', 1); end if;
  if btrim(v_name) = '' then v_name := 'Cliente Zelupia'; end if;
  v_name := left(v_name, 120);
  if v_phone is not null and char_length(v_phone) not between 8 and 30 then v_phone := null; end if;
  insert into public.profiles (id, display_name, phone)
  values (new.id, v_name, v_phone)
  on conflict (id) do nothing;
  return new;
end;
$$;
revoke all on function private.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
after insert on auth.users
for each row execute function private.handle_new_user();

-- Contas locais antigas que ficaram sem perfil.
insert into public.profiles (id, display_name)
select u.id, coalesce(nullif(left(btrim(u.raw_user_meta_data ->> 'display_name'), 120), ''), nullif(split_part(coalesce(u.email, ''), '@', 1), ''), 'Cliente Zelupia')
from auth.users u
where not exists (select 1 from public.profiles p where p.id = u.id)
on conflict (id) do nothing;


-- Migration: 20261120130000_day_hours_with_break.sql
-- Expediente do dia em uma única operação: entrada, intervalo opcional e saída.
-- Substitui os períodos já cadastrados naquele dia da semana para o profissional,
-- gravando 1 período (sem intervalo) ou 2 períodos (antes e depois do intervalo).
-- Tudo na mesma transação: ou o dia inteiro é salvo, ou nada muda.
-- Os horários livres mostrados aos clientes (available_slots) já usam esses períodos,
-- então o intervalo deixa automaticamente de oferecer horários.
-- Alterar o expediente não cancela reservas já confirmadas.
create function private.save_day_hours(
  p_professional uuid,
  p_weekday integer,
  p_start integer,
  p_break_start integer,
  p_break_end integer,
  p_end integer
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_space uuid;
begin
  select establishment_id into v_space from public.professionals where id = p_professional for update;
  if v_space is null or not private.can_access(v_space, true) then
    raise exception 'Sem permissão para alterar horários.' using errcode = '42501';
  end if;
  if p_weekday is null or p_weekday not between 0 and 6 then
    raise exception 'Dia da semana inválido.' using errcode = '22023';
  end if;
  if p_start is null or p_end is null or p_start < 0 or p_end > 1440 or p_start >= p_end then
    raise exception 'A saída precisa ser depois da entrada.' using errcode = '22023';
  end if;
  if (p_break_start is null) <> (p_break_end is null) then
    raise exception 'Informe a saída e o retorno do intervalo, ou deixe os dois em branco.' using errcode = '22023';
  end if;
  if p_break_start is not null and not (p_start < p_break_start and p_break_start < p_break_end and p_break_end < p_end) then
    raise exception 'O intervalo precisa ficar entre a entrada e a saída, com o retorno depois da saída para o intervalo.' using errcode = '22023';
  end if;

  delete from public.weekly_availability where professional_id = p_professional and weekday = p_weekday;
  if p_break_start is null then
    insert into public.weekly_availability(establishment_id, professional_id, weekday, start_minute, end_minute)
    values (v_space, p_professional, p_weekday, p_start, p_end);
  else
    insert into public.weekly_availability(establishment_id, professional_id, weekday, start_minute, end_minute)
    values (v_space, p_professional, p_weekday, p_start, p_break_start),
           (v_space, p_professional, p_weekday, p_break_end, p_end);
  end if;
  perform private.audit('hours.updated', p_professional, v_space);
end;
$$;

create function public.save_day_hours(
  p_professional uuid,
  p_weekday integer,
  p_start integer,
  p_break_start integer,
  p_break_end integer,
  p_end integer
) returns void
language sql security invoker set search_path = '' as $$
  select private.save_day_hours(p_professional, p_weekday, p_start, p_break_start, p_break_end, p_end);
$$;

revoke all on function private.save_day_hours(uuid, integer, integer, integer, integer, integer) from public, anon, authenticated;
revoke all on function public.save_day_hours(uuid, integer, integer, integer, integer, integer) from public, anon, authenticated;
grant execute on function private.save_day_hours(uuid, integer, integer, integer, integer, integer) to authenticated;
grant execute on function public.save_day_hours(uuid, integer, integer, integer, integer, integer) to authenticated;


-- Migration: 20261120140000_legal_acceptances.sql
-- Registro de aceite dos Termos de Uso e da Política de Privacidade (prova do consentimento)
-- e da autorização opcional de divulgação do estabelecimento em canais de marketing.
-- Tudo no schema private: não é exposto pela API; leitura e escrita somente pelas RPCs abaixo.

-- Versão vigente dos documentos legais. Ao publicar nova versão, criar migration que troque
-- este valor e atualizar LEGAL_VERSION em src/lib/legal.ts.
create function private.current_legal_version() returns text
language sql immutable set search_path = '' as $$ select '2026-11-20'::text $$;
grant execute on function private.current_legal_version() to authenticated;

create table private.legal_acceptances (
  id bigint generated always as identity primary key,
  -- Mantém a prova mesmo se a conta for excluída depois (user_id fica nulo).
  user_id uuid references auth.users(id) on delete set null,
  document text not null check (document in ('terms', 'privacy')),
  version text not null check (char_length(version) between 1 and 40),
  establishment_id uuid references public.establishments(id),
  context text not null check (context in ('signup', 'space_signup', 'reacceptance')),
  accepted_at timestamptz not null default now()
);
create index legal_acceptances_user_idx on private.legal_acceptances(user_id, document, version);
revoke all on private.legal_acceptances from public, anon, authenticated;

create table private.space_marketing_consent (
  establishment_id uuid primary key references public.establishments(id),
  granted boolean not null,
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);
revoke all on private.space_marketing_consent from public, anon, authenticated;

-- Cadastro: se o app enviou terms_version nos metadados do signUp, registra o aceite.
create or replace function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_name text := btrim(coalesce(new.raw_user_meta_data ->> 'display_name', ''));
  v_phone text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'phone', '')), '');
  v_terms text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'terms_version', '')), '');
begin
  if v_name = '' then v_name := split_part(coalesce(new.email, ''), '@', 1); end if;
  if btrim(v_name) = '' then v_name := 'Cliente Zelupia'; end if;
  v_name := left(v_name, 120);
  if v_phone is not null and char_length(v_phone) not between 8 and 30 then v_phone := null; end if;
  insert into public.profiles (id, display_name, phone)
  values (new.id, v_name, v_phone)
  on conflict (id) do nothing;
  if v_terms is not null then
    insert into private.legal_acceptances (user_id, document, version, context)
    values (new.id, 'terms', left(v_terms, 40), 'signup'), (new.id, 'privacy', left(v_terms, 40), 'signup');
  end if;
  return new;
end;
$$;

-- Situação do usuário logado em relação à versão vigente.
create function private.my_legal_status() returns table(current_version text, accepted boolean)
language sql stable security definer set search_path = '' as $$
  select private.current_legal_version(),
    exists (select 1 from private.legal_acceptances a where a.user_id = auth.uid() and a.document = 'terms' and a.version = private.current_legal_version())
    and exists (select 1 from private.legal_acceptances a where a.user_id = auth.uid() and a.document = 'privacy' and a.version = private.current_legal_version());
$$;
create function public.my_legal_status() returns table(current_version text, accepted boolean)
language sql stable security invoker set search_path = '' as $$ select * from private.my_legal_status() $$;

-- Aceite da versão vigente por quem já tem conta (contas antigas ou após atualização dos termos).
create function private.accept_legal_terms(p_version text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode = '42501'; end if;
  if p_version is distinct from private.current_legal_version() then
    raise exception 'Os termos foram atualizados. Recarregue a página e leia a versão atual.' using errcode = '22023';
  end if;
  insert into private.legal_acceptances (user_id, document, version, context)
  values (auth.uid(), 'terms', p_version, 'reacceptance'), (auth.uid(), 'privacy', p_version, 'reacceptance');
end;
$$;
create function public.accept_legal_terms(p_version text) returns void
language sql security invoker set search_path = '' as $$ select private.accept_legal_terms(p_version) $$;

-- Cadastro de espaço passa a exigir o aceite dos termos e registra a autorização de divulgação.
-- A versão antiga (sem aceite) é removida para que não seja possível contorná-lo.
drop function public.create_space(text, text, text, text);
create function private.create_space_with_terms(p_name text, p_category text, p_city text, p_neighborhood text, p_terms_version text, p_marketing boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if p_terms_version is distinct from private.current_legal_version() then
    raise exception 'Aceite os Termos de Uso e a Política de Privacidade vigentes para cadastrar o espaço.' using errcode = '22023';
  end if;
  v_id := private.create_space(p_name, p_category, p_city, p_neighborhood);
  insert into private.legal_acceptances (user_id, document, version, establishment_id, context)
  values (auth.uid(), 'terms', p_terms_version, v_id, 'space_signup'), (auth.uid(), 'privacy', p_terms_version, v_id, 'space_signup');
  insert into private.space_marketing_consent (establishment_id, granted, updated_by)
  values (v_id, coalesce(p_marketing, false), auth.uid());
  return v_id;
end;
$$;
create function public.create_space(p_name text, p_category text, p_city text, p_neighborhood text, p_terms_version text, p_marketing boolean default false)
returns uuid language sql security invoker set search_path = '' as $$
  select private.create_space_with_terms(p_name, p_category, p_city, p_neighborhood, p_terms_version, p_marketing)
$$;

-- Autorização de divulgação: leitura e revogação a qualquer momento por quem gerencia o espaço.
create function private.space_marketing_consent(p_space uuid) returns boolean
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.can_access(p_space, false) then raise exception 'Sem acesso a este espaço.' using errcode = '42501'; end if;
  return coalesce((select granted from private.space_marketing_consent where establishment_id = p_space), false);
end;
$$;
create function public.space_marketing_consent(p_space uuid) returns boolean
language sql stable security invoker set search_path = '' as $$ select private.space_marketing_consent(p_space) $$;

create function private.set_space_marketing_consent(p_space uuid, p_granted boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.can_access(p_space, true) then raise exception 'Sem permissão para alterar este espaço.' using errcode = '42501'; end if;
  insert into private.space_marketing_consent (establishment_id, granted, updated_by, updated_at)
  values (p_space, coalesce(p_granted, false), auth.uid(), now())
  on conflict (establishment_id) do update set granted = excluded.granted, updated_by = excluded.updated_by, updated_at = excluded.updated_at;
  perform private.audit(case when p_granted then 'marketing.granted' else 'marketing.revoked' end, p_space, p_space);
end;
$$;
create function public.set_space_marketing_consent(p_space uuid, p_granted boolean) returns void
language sql security invoker set search_path = '' as $$ select private.set_space_marketing_consent(p_space, p_granted) $$;

revoke all on function
  private.my_legal_status(), private.accept_legal_terms(text),
  private.create_space_with_terms(text, text, text, text, text, boolean),
  private.space_marketing_consent(uuid), private.set_space_marketing_consent(uuid, boolean),
  public.my_legal_status(), public.accept_legal_terms(text),
  public.create_space(text, text, text, text, text, boolean),
  public.space_marketing_consent(uuid), public.set_space_marketing_consent(uuid, boolean)
from public, anon, authenticated;
grant execute on function
  private.my_legal_status(), private.accept_legal_terms(text),
  private.create_space_with_terms(text, text, text, text, text, boolean),
  private.space_marketing_consent(uuid), private.set_space_marketing_consent(uuid, boolean),
  public.my_legal_status(), public.accept_legal_terms(text),
  public.create_space(text, text, text, text, text, boolean),
  public.space_marketing_consent(uuid), public.set_space_marketing_consent(uuid, boolean)
to authenticated;
-- private.create_space continua executável apenas como etapa interna de create_space_with_terms.
revoke execute on function private.create_space(text, text, text, text) from authenticated;


-- Migration: 20261120150000_space_images.sql
-- Fotos de capa e de perfil (logo) enviadas pelo próprio estabelecimento.
-- Arquivos no bucket público space-images, em <establishment_id>/<cover|logo>-<uuid>.<ext>.
-- Somente owner/manager do espaço (ou admin) enviam e removem arquivos da pasta do espaço.
-- A troca da imagem exibida passa pela RPC set_space_image, que valida dono, tipo e existência do arquivo.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('space-images', 'space-images', true, 5242880, array['image/webp', 'image/jpeg', 'image/png'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

create policy space_images_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'space-images'
  and name ~ '^[0-9a-f-]{36}/(cover|logo)-[0-9a-f-]{36}\.(webp|jpg|png)$'
  and private.can_access((storage.foldername(name))[1]::uuid, true)
);
create policy space_images_delete on storage.objects for delete to authenticated
using (
  bucket_id = 'space-images'
  and name ~ '^[0-9a-f-]{36}/'
  and private.can_access((storage.foldername(name))[1]::uuid, true)
);
-- Leitura pública pela URL do bucket; listagem pela API restrita a quem gerencia o espaço.
create policy space_images_select on storage.objects for select to authenticated
using (
  bucket_id = 'space-images'
  and name ~ '^[0-9a-f-]{36}/'
  and private.can_access((storage.foldername(name))[1]::uuid, false)
);

alter table public.establishments
  add column cover_path text,
  add column logo_path text,
  add constraint establishments_cover_path_check check (
    cover_path is null or (cover_path ~ '^[0-9a-f-]{36}/cover-[0-9a-f-]{36}\.(webp|jpg|png)$' and split_part(cover_path, '/', 1) = id::text)
  ),
  add constraint establishments_logo_path_check check (
    logo_path is null or (logo_path ~ '^[0-9a-f-]{36}/logo-[0-9a-f-]{36}\.(webp|jpg|png)$' and split_part(logo_path, '/', 1) = id::text)
  );
comment on column public.establishments.cover_path is 'Foto de capa no bucket space-images. Nula: usa image_path ilustrativa.';
comment on column public.establishments.logo_path is 'Foto de perfil/logo no bucket space-images.';

-- Define ou remove (p_path nulo) a capa ou o logo. Devolve o caminho anterior para o app apagar o arquivo antigo.
create function private.set_space_image(p_space uuid, p_kind text, p_path text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_old text;
begin
  if not private.can_access(p_space, true) then raise exception 'Sem permissão para alterar as fotos deste espaço.' using errcode = '42501'; end if;
  if p_kind not in ('cover', 'logo') then raise exception 'Tipo de imagem inválido.' using errcode = '22023'; end if;
  if p_path is not null then
    if split_part(p_path, '/', 1) <> p_space::text or split_part(split_part(p_path, '/', 2), '-', 1) <> p_kind then
      raise exception 'Arquivo não pertence a este espaço.' using errcode = '22023';
    end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'space-images' and o.name = p_path) then
      raise exception 'Envie a imagem antes de salvá-la.' using errcode = '22023';
    end if;
  end if;
  if p_kind = 'cover' then
    select cover_path into v_old from public.establishments where id = p_space for update;
    update public.establishments set cover_path = p_path where id = p_space;
  else
    select logo_path into v_old from public.establishments where id = p_space for update;
    update public.establishments set logo_path = p_path where id = p_space;
  end if;
  perform private.audit('space.image.' || p_kind, p_space, p_space);
  return v_old;
end;
$$;
create function public.set_space_image(p_space uuid, p_kind text, p_path text) returns text
language sql security invoker set search_path = '' as $$ select private.set_space_image(p_space, p_kind, p_path) $$;
revoke all on function private.set_space_image(uuid, text, text), public.set_space_image(uuid, text, text) from public, anon, authenticated;
grant execute on function private.set_space_image(uuid, text, text), public.set_space_image(uuid, text, text) to authenticated;

-- Catálogo passa a devolver capa e logo.
drop function public.search_catalog(text, text, text, text, integer, integer);
create function public.search_catalog(p_city text, p_query text default '', p_category text default '', p_sort text default 'name', p_limit integer default 12, p_offset integer default 0)
returns table (id uuid, slug text, name text, category_id text, city text, neighborhood text, description text, image_path text, cover_path text, logo_path text, is_demo boolean, price_cents integer, total_count bigint)
language sql stable security invoker set search_path = '' as $$
  with matching as (
    select e.id, e.slug, e.name, e.category_id, e.city, e.neighborhood, e.description, e.image_path, e.cover_path, e.logo_path, e.is_demo,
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
revoke all on function public.search_catalog(text, text, text, text, integer, integer) from public;
grant execute on function public.search_catalog(text, text, text, text, integer, integer) to anon, authenticated;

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

COMMIT;
