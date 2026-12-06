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


-- Migration: 20261128120000_trial_billing.sql
-- Teste grátis (demo) e assinatura dos espaços.
--
-- Todo espaço novo ganha um teste grátis (padrão: 7 dias). Depois disso o responsável
-- paga por PIX e a administração registra o pagamento. Espaço com teste vencido,
-- pagamento vencido (após a tolerância) ou suspenso:
--   * some do catálogo e não recebe novos agendamentos;
--   * continua com o painel aberto para consulta, mas sem poder alterar nada;
--   * vê os dados do PIX para regularizar.
-- Os dados de cobrança ficam no schema private (não aparecem no catálogo público).

create table private.platform_settings (
  id boolean primary key default true check (id),
  trial_days integer not null default 7 check (trial_days between 1 and 90),
  grace_days integer not null default 3 check (grace_days between 0 and 30),
  plan_name text not null default 'Plano mensal Zelupia' check (char_length(btrim(plan_name)) between 1 and 80),
  plan_price_cents integer not null default 4990 check (plan_price_cents between 0 and 10000000),
  billing_period_days integer not null default 30 check (billing_period_days between 1 and 366),
  pix_key_type text not null default '' check (pix_key_type in ('', 'cpf', 'cnpj', 'email', 'phone', 'random')),
  pix_key text not null default '' check (char_length(pix_key) <= 77),
  pix_holder text not null default '' check (char_length(pix_holder) <= 25),
  pix_city text not null default '' check (char_length(pix_city) <= 15),
  payment_instructions text not null default '' check (char_length(payment_instructions) <= 1000),
  support_contact text not null default '' check (char_length(support_contact) <= 120),
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id) on delete set null
);
insert into private.platform_settings default values;
alter table private.platform_settings enable row level security;
revoke all on private.platform_settings from public, anon, authenticated;

create table private.space_billing (
  establishment_id uuid primary key references public.establishments(id) on delete cascade,
  plan_status text not null default 'trial' check (plan_status in ('trial', 'active', 'suspended')),
  trial_ends_at timestamptz,
  paid_until timestamptz, -- null com plan_status 'active' = sem vencimento (cortesia/parceria)
  last_payment_at timestamptz,
  admin_note text not null default '' check (char_length(admin_note) <= 300),
  updated_at timestamptz not null default now()
);
alter table private.space_billing enable row level security;
revoke all on private.space_billing from public, anon, authenticated;

-- Espaços que já existiam seguem ativos, sem vencimento.
insert into private.space_billing (establishment_id, plan_status)
select id, 'active' from public.establishments on conflict do nothing;

-- Espaço novo começa o teste grátis. Espaços de exemplo (is_demo) ficam ativos.
create function private.start_space_trial() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into private.space_billing (establishment_id, plan_status, trial_ends_at)
  values (
    new.id,
    case when new.is_demo then 'active' else 'trial' end,
    case when new.is_demo then null
      else now() + make_interval(days => (select trial_days from private.platform_settings)) end
  )
  on conflict (establishment_id) do nothing;
  return new;
end;
$$;
create trigger establishments_start_trial after insert on public.establishments
for each row execute function private.start_space_trial();

-- Situação calculada da assinatura.
--   trial / trial_ending (faltam até 3 dias) / trial_expired
--   active / due_soon (vence em até 5 dias) / overdue (vencido, dentro da tolerância) / expired
--   suspended
create function private.billing_state(p_space uuid)
returns table (status text, plan_status text, ends_at timestamptz, days_left integer, blocked boolean)
language sql stable security definer set search_path = '' as $$
  with b as (
    select sb.plan_status,
      case sb.plan_status when 'trial' then sb.trial_ends_at when 'active' then sb.paid_until end as ends_at,
      s.grace_days
    from private.space_billing sb cross join private.platform_settings s
    where sb.establishment_id = p_space
  ), calc as (
    select b.*,
      case
        when b.plan_status = 'suspended' then 'suspended'
        when b.plan_status = 'trial' and (b.ends_at is null or b.ends_at <= now()) then 'trial_expired'
        when b.plan_status = 'trial' and b.ends_at <= now() + interval '3 days' then 'trial_ending'
        when b.plan_status = 'trial' then 'trial'
        when b.ends_at is null then 'active'
        when b.ends_at > now() + interval '5 days' then 'active'
        when b.ends_at > now() then 'due_soon'
        when b.ends_at + make_interval(days => b.grace_days) > now() then 'overdue'
        else 'expired'
      end as status
    from b
  )
  select c.status, c.plan_status, c.ends_at,
    case when c.ends_at is null then null
      else ceil(extract(epoch from (c.ends_at - now())) / 86400)::integer end,
    c.status in ('suspended', 'trial_expired', 'expired')
  from calc c
  union all
  -- Sem registro de cobrança: tratado como ativo (não deveria acontecer).
  select 'active', 'active', null::timestamptz, null::integer, false
  where not exists (select 1 from private.space_billing where establishment_id = p_space);
$$;

create function private.space_billing_ok(p_space uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select not blocked from private.billing_state(p_space) limit 1), true);
$$;

-- Escrita pelo painel exige assinatura em dia. A administração continua podendo editar.
create or replace function private.can_access(p_space uuid, p_write boolean default false) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare v_member boolean;
begin
  if auth.uid() is null then return false; end if;
  if private.is_admin() then return true; end if;
  v_member := exists (
    select 1 from public.establishment_members
    where establishment_id = p_space and user_id = auth.uid()
      and (not p_write or permission in ('owner', 'manager'))
  );
  if v_member and p_write and not private.space_billing_ok(p_space) then
    raise exception 'O período de uso deste espaço terminou. Regularize a assinatura em Assinatura para voltar a editar.'
      using errcode = '42501';
  end if;
  return v_member;
end;
$$;

-- Catálogo: espaço bloqueado deixa de aparecer para o público.
drop policy establishments_public_read on public.establishments;
create policy establishments_public_read on public.establishments for select to anon, authenticated
  using (published and private.space_billing_ok(id));

-- Horários e reservas: espaço bloqueado não recebe novos agendamentos.
create or replace function private.public_slots(p_professional uuid, p_service uuid, p_day date)
returns table (starts_at timestamptz, ends_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select s.* from private.available_slots(p_professional, p_service, p_day, null) s
  where private.space_billing_ok((select establishment_id from public.professionals where id = p_professional));
$$;

create or replace function private.book_checked(p_professional uuid, p_service uuid, p_starts_at timestamptz, p_key uuid, p_expected_price integer, p_expected_duration integer)
returns uuid language plpgsql security definer set search_path = '' as $$
declare s public.services;
begin
  if auth.uid() is null or p_key is null then raise exception 'Entre na sua conta para agendar.' using errcode = '42501'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text || p_key::text, 0));
  if exists (select 1 from public.calendar_entries where customer_id = auth.uid() and idempotency_key = p_key) then
    return private.book_appointment(p_professional, p_service, p_starts_at, p_key);
  end if;
  if not private.space_billing_ok((select establishment_id from public.professionals where id = p_professional)) then
    raise exception 'Este espaço não está recebendo agendamentos no momento.' using errcode = '22023';
  end if;
  perform 1 from public.professionals where id = p_professional for update;
  select * into s from public.services where id = p_service for share;
  if s.id is null or p_expected_price is distinct from s.price_cents or p_expected_duration is distinct from s.duration_minutes + s.buffer_minutes then
    raise exception 'O preço ou a duração mudou. Atualize os serviços antes de confirmar.' using errcode = '22023';
  end if;
  return private.book_appointment(p_professional, p_service, p_starts_at, p_key);
end;
$$;

-- Oferta do teste grátis (texto do cadastro de espaço).
create function private.trial_offer() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('trial_days', trial_days, 'plan_name', plan_name,
    'price_cents', plan_price_cents, 'period_days', billing_period_days)
  from private.platform_settings;
$$;
create function public.trial_offer() returns jsonb
language sql stable security invoker set search_path = '' as $$ select private.trial_offer() $$;

-- Situação da assinatura + dados de pagamento, para quem acessa o espaço.
create function private.space_billing_info(p_space uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v jsonb;
begin
  if not private.can_access(p_space, false) then raise exception 'Sem acesso a este espaço.' using errcode = '42501'; end if;
  select jsonb_build_object(
    'status', st.status, 'plan_status', st.plan_status, 'ends_at', st.ends_at, 'days_left', st.days_left,
    'blocked', st.blocked, 'trial_ends_at', sb.trial_ends_at, 'paid_until', sb.paid_until,
    'grace_days', s.grace_days, 'trial_days', s.trial_days, 'plan_name', s.plan_name,
    'price_cents', s.plan_price_cents, 'period_days', s.billing_period_days,
    'pix_key_type', s.pix_key_type, 'pix_key', s.pix_key, 'pix_holder', s.pix_holder, 'pix_city', s.pix_city,
    'payment_instructions', s.payment_instructions, 'support_contact', s.support_contact)
  into v
  from private.billing_state(p_space) st
  cross join private.platform_settings s
  left join private.space_billing sb on sb.establishment_id = p_space;
  return v;
end;
$$;
create function public.space_billing(p_space uuid) returns jsonb
language sql stable security invoker set search_path = '' as $$ select private.space_billing_info(p_space) $$;

-- Administração: configurações.
create function private.admin_platform_settings() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  return (select jsonb_build_object(
    'trial_days', trial_days, 'grace_days', grace_days, 'plan_name', plan_name,
    'price_cents', plan_price_cents, 'period_days', billing_period_days,
    'pix_key_type', pix_key_type, 'pix_key', pix_key, 'pix_holder', pix_holder, 'pix_city', pix_city,
    'payment_instructions', payment_instructions, 'support_contact', support_contact, 'updated_at', updated_at)
    from private.platform_settings);
end;
$$;
create function public.admin_platform_settings() returns jsonb
language sql stable security invoker set search_path = '' as $$ select private.admin_platform_settings() $$;

create function private.admin_save_platform_settings(
  p_trial_days integer, p_grace_days integer, p_plan_name text, p_price_cents integer, p_period_days integer,
  p_pix_key_type text, p_pix_key text, p_pix_holder text, p_pix_city text, p_instructions text, p_support text
) returns void language plpgsql security definer set search_path = '' as $$
declare v_key text := btrim(coalesce(p_pix_key, ''));
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  if v_key <> '' and (
    (p_pix_key_type = 'cpf' and v_key !~ '^\d{11}$') or
    (p_pix_key_type = 'cnpj' and v_key !~ '^\d{14}$') or
    (p_pix_key_type = 'phone' and v_key !~ '^\+55\d{10,11}$') or
    (p_pix_key_type = 'email' and v_key !~ '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$') or
    (p_pix_key_type = 'random' and v_key !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') or
    p_pix_key_type = ''
  ) then
    raise exception 'Chave PIX inválida para o tipo escolhido.' using errcode = '22023';
  end if;
  update private.platform_settings set
    trial_days = p_trial_days, grace_days = p_grace_days, plan_name = btrim(p_plan_name),
    plan_price_cents = p_price_cents, billing_period_days = p_period_days,
    pix_key_type = case when v_key = '' then '' else p_pix_key_type end, pix_key = v_key,
    pix_holder = btrim(coalesce(p_pix_holder, '')), pix_city = btrim(coalesce(p_pix_city, '')),
    payment_instructions = coalesce(p_instructions, ''), support_contact = btrim(coalesce(p_support, '')),
    updated_at = now(), updated_by = auth.uid()
  where id;
  perform private.audit('billing.settings', null, null);
end;
$$;
create function public.admin_save_platform_settings(
  p_trial_days integer, p_grace_days integer, p_plan_name text, p_price_cents integer, p_period_days integer,
  p_pix_key_type text, p_pix_key text, p_pix_holder text, p_pix_city text, p_instructions text, p_support text
) returns void language sql security invoker set search_path = '' as $$
  select private.admin_save_platform_settings(p_trial_days, p_grace_days, p_plan_name, p_price_cents, p_period_days,
    p_pix_key_type, p_pix_key, p_pix_holder, p_pix_city, p_instructions, p_support)
$$;

-- Administração: lista de espaços com a situação da assinatura.
create function private.admin_billing_list(p_query text, p_status text, p_limit integer, p_offset integer)
returns table (id uuid, name text, city text, owner_name text, owner_email text, review_status text,
  status text, plan_status text, trial_ends_at timestamptz, paid_until timestamptz, ends_at timestamptz,
  days_left integer, blocked boolean, last_payment_at timestamptz, admin_note text, created_at timestamptz, total_count bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  return query
  with rows as (
    select e.id, e.name, e.city,
      (select p.display_name from public.establishment_members m join public.profiles p on p.id = m.user_id
        where m.establishment_id = e.id and m.permission = 'owner' order by m.created_at limit 1) as owner_name,
      (select u.email::text from public.establishment_members m join auth.users u on u.id = m.user_id
        where m.establishment_id = e.id and m.permission = 'owner' order by m.created_at limit 1) as owner_email,
      e.review_status, st.status, st.plan_status, sb.trial_ends_at, sb.paid_until, st.ends_at, st.days_left, st.blocked,
      sb.last_payment_at, coalesce(sb.admin_note, '') as admin_note, e.created_at
    from public.establishments e
    cross join lateral private.billing_state(e.id) st
    left join private.space_billing sb on sb.establishment_id = e.id
  )
  select r.*, count(*) over () from rows r
  where (coalesce(p_query, '') = '' or position(lower(left(p_query, 120)) in lower(r.name || ' ' || coalesce(r.owner_name, '') || ' ' || coalesce(r.owner_email, ''))) > 0)
    and (coalesce(p_status, '') = ''
      or (p_status = 'trial' and r.status in ('trial', 'trial_ending'))
      or (p_status = 'attention' and r.status in ('trial_ending', 'due_soon', 'overdue'))
      or (p_status = 'blocked' and r.blocked)
      or (p_status = 'active' and r.status in ('active', 'due_soon', 'overdue'))
      or (p_status = 'suspended' and r.status = 'suspended'))
  order by r.blocked desc, r.ends_at asc nulls last, r.name, r.id
  limit least(greatest(p_limit, 1), 50) offset least(greatest(p_offset, 0), 10000);
end;
$$;
create function public.admin_billing_list(p_query text default '', p_status text default '', p_limit integer default 20, p_offset integer default 0)
returns table (id uuid, name text, city text, owner_name text, owner_email text, review_status text,
  status text, plan_status text, trial_ends_at timestamptz, paid_until timestamptz, ends_at timestamptz,
  days_left integer, blocked boolean, last_payment_at timestamptz, admin_note text, created_at timestamptz, total_count bigint)
language sql stable security invoker set search_path = '' as $$ select * from private.admin_billing_list(p_query, p_status, p_limit, p_offset) $$;

-- Administração: ações sobre a assinatura de um espaço.
--   extend_trial      soma p_days ao teste (a partir de hoje, se já venceu)
--   register_payment  registra pagamento: vale até p_until ou soma um período
--   courtesy          ativo sem vencimento
--   suspend           suspende (some do catálogo, painel só leitura)
--   reactivate        tira a suspensão (volta para teste ou plano, conforme datas)
create function private.admin_set_billing(p_space uuid, p_action text, p_days integer default null, p_until date default null, p_note text default '')
returns void language plpgsql security definer set search_path = '' as $$
declare
  b private.space_billing;
  s private.platform_settings;
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  if char_length(coalesce(p_note, '')) > 300 then raise exception 'Observação muito longa.' using errcode = '22023'; end if;
  select * into s from private.platform_settings;
  insert into private.space_billing (establishment_id, plan_status) values (p_space, 'active') on conflict do nothing;
  select * into b from private.space_billing where establishment_id = p_space for update;
  if not exists (select 1 from public.establishments where id = p_space) then raise exception 'Espaço não encontrado.' using errcode = '22023'; end if;

  if p_action = 'extend_trial' then
    if p_days is null or p_days not between 1 and 90 then raise exception 'Informe de 1 a 90 dias.' using errcode = '22023'; end if;
    update private.space_billing set plan_status = 'trial',
      trial_ends_at = greatest(coalesce(trial_ends_at, now()), now()) + make_interval(days => p_days)
    where establishment_id = p_space;
  elsif p_action = 'register_payment' then
    if p_until is not null and p_until < current_date then raise exception 'A data de validade precisa ser hoje ou depois.' using errcode = '22023'; end if;
    update private.space_billing set plan_status = 'active', last_payment_at = now(),
      paid_until = case
        when p_until is not null then (p_until + 1)::timestamp at time zone 'America/Fortaleza'
        else greatest(coalesce(paid_until, now()), now()) + make_interval(days => coalesce(p_days, s.billing_period_days))
      end
    where establishment_id = p_space;
  elsif p_action = 'courtesy' then
    update private.space_billing set plan_status = 'active', paid_until = null where establishment_id = p_space;
  elsif p_action = 'suspend' then
    update private.space_billing set plan_status = 'suspended' where establishment_id = p_space;
  elsif p_action = 'reactivate' then
    update private.space_billing set plan_status = case
        when paid_until is not null or trial_ends_at is null then 'active' else 'trial' end
    where establishment_id = p_space;
  else
    raise exception 'Ação inválida.' using errcode = '22023';
  end if;

  update private.space_billing set updated_at = now(),
    admin_note = case when btrim(coalesce(p_note, '')) <> '' then btrim(p_note) else admin_note end
  where establishment_id = p_space;
  perform private.audit('billing.' || p_action, p_space, p_space);
end;
$$;
create function public.admin_set_billing(p_space uuid, p_action text, p_days integer default null, p_until date default null, p_note text default '')
returns void language sql security invoker set search_path = '' as $$ select private.admin_set_billing(p_space, p_action, p_days, p_until, p_note) $$;

-- Permissões explícitas.
revoke all on function
  private.start_space_trial(), private.billing_state(uuid), private.space_billing_ok(uuid),
  private.trial_offer(), private.space_billing_info(uuid), private.admin_platform_settings(),
  private.admin_save_platform_settings(integer, integer, text, integer, integer, text, text, text, text, text, text),
  private.admin_billing_list(text, text, integer, integer),
  private.admin_set_billing(uuid, text, integer, date, text),
  public.trial_offer(), public.space_billing(uuid), public.admin_platform_settings(),
  public.admin_save_platform_settings(integer, integer, text, integer, integer, text, text, text, text, text, text),
  public.admin_billing_list(text, text, integer, integer),
  public.admin_set_billing(uuid, text, integer, date, text)
from public, anon, authenticated;
-- space_billing_ok é usado pela política pública do catálogo.
grant execute on function private.space_billing_ok(uuid) to anon, authenticated;
grant execute on function private.trial_offer(), public.trial_offer() to anon, authenticated;
grant execute on function
  private.space_billing_info(uuid), private.admin_platform_settings(),
  private.admin_save_platform_settings(integer, integer, text, integer, integer, text, text, text, text, text, text),
  private.admin_billing_list(text, text, integer, integer),
  private.admin_set_billing(uuid, text, integer, date, text),
  public.space_billing(uuid), public.admin_platform_settings(),
  public.admin_save_platform_settings(integer, integer, text, integer, integer, text, text, text, text, text, text),
  public.admin_billing_list(text, text, integer, integer),
  public.admin_set_billing(uuid, text, integer, date, text)
to authenticated;


-- Migration: 20261128130000_fix_platform_settings_update.sql
-- O Supabase recusa UPDATE sem WHERE (pg-safeupdate) em chamadas pela API.
-- platform_settings tem uma única linha (id = true); o WHERE deixa isso explícito.
create or replace function private.admin_save_platform_settings(
  p_trial_days integer, p_grace_days integer, p_plan_name text, p_price_cents integer, p_period_days integer,
  p_pix_key_type text, p_pix_key text, p_pix_holder text, p_pix_city text, p_instructions text, p_support text
) returns void language plpgsql security definer set search_path = '' as $$
declare v_key text := btrim(coalesce(p_pix_key, ''));
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  if v_key <> '' and (
    (p_pix_key_type = 'cpf' and v_key !~ '^\d{11}$') or
    (p_pix_key_type = 'cnpj' and v_key !~ '^\d{14}$') or
    (p_pix_key_type = 'phone' and v_key !~ '^\+55\d{10,11}$') or
    (p_pix_key_type = 'email' and v_key !~ '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$') or
    (p_pix_key_type = 'random' and v_key !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') or
    p_pix_key_type = ''
  ) then
    raise exception 'Chave PIX inválida para o tipo escolhido.' using errcode = '22023';
  end if;
  update private.platform_settings set
    trial_days = p_trial_days, grace_days = p_grace_days, plan_name = btrim(p_plan_name),
    plan_price_cents = p_price_cents, billing_period_days = p_period_days,
    pix_key_type = case when v_key = '' then '' else p_pix_key_type end, pix_key = v_key,
    pix_holder = btrim(coalesce(p_pix_holder, '')), pix_city = btrim(coalesce(p_pix_city, '')),
    payment_instructions = coalesce(p_instructions, ''), support_contact = btrim(coalesce(p_support, '')),
    updated_at = now(), updated_by = auth.uid()
  where id;
  perform private.audit('billing.settings', null, null);
end;
$$;


-- Migration: 20261128140000_professional_photos.sql
-- Foto de perfil dos profissionais.
-- Arquivo WebP pequeno (400×400, recortado e comprimido no navegador) no bucket space-images,
-- em <establishment_id>/professional-<uuid>.webp. O banco guarda só o caminho.

alter table public.professionals
  add column photo_path text,
  add constraint professionals_photo_path_check check (
    photo_path is null or (
      photo_path ~ '^[0-9a-f-]{36}/professional-[0-9a-f-]{36}\.webp$'
      and split_part(photo_path, '/', 1) = establishment_id::text
    )
  );
comment on column public.professionals.photo_path is 'Foto de perfil no bucket space-images (WebP 400×400).';

-- Envio permitido também para fotos de profissionais (somente WebP).
drop policy space_images_insert on storage.objects;
create policy space_images_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'space-images'
  and (
    name ~ '^[0-9a-f-]{36}/(cover|logo)-[0-9a-f-]{36}\.(webp|jpg|png)$'
    or name ~ '^[0-9a-f-]{36}/professional-[0-9a-f-]{36}\.webp$'
  )
  and private.can_access((storage.foldername(name))[1]::uuid, true)
);

-- Define ou remove (p_path nulo) a foto. Devolve o caminho anterior para o app apagar o arquivo antigo.
create function private.set_professional_photo(p_professional uuid, p_path text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_space uuid; v_old text;
begin
  select establishment_id, photo_path into v_space, v_old from public.professionals where id = p_professional for update;
  if v_space is null then raise exception 'Profissional não encontrado.' using errcode = '22023'; end if;
  if not private.can_access(v_space, true) then raise exception 'Sem permissão para alterar este profissional.' using errcode = '42501'; end if;
  if p_path is not null then
    if p_path !~ ('^' || v_space::text || '/professional-[0-9a-f-]{36}\.webp$') then
      raise exception 'Arquivo não pertence a este espaço.' using errcode = '22023';
    end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'space-images' and o.name = p_path) then
      raise exception 'Envie a imagem antes de salvá-la.' using errcode = '22023';
    end if;
  end if;
  update public.professionals set photo_path = p_path where id = p_professional;
  perform private.audit('professional.photo', p_professional, v_space);
  return case when v_old is distinct from p_path then v_old end;
end;
$$;
create function public.set_professional_photo(p_professional uuid, p_path text) returns text
language sql security invoker set search_path = '' as $$ select private.set_professional_photo(p_professional, p_path) $$;

revoke all on function private.set_professional_photo(uuid, text), public.set_professional_photo(uuid, text) from public, anon, authenticated;
grant execute on function private.set_professional_photo(uuid, text), public.set_professional_photo(uuid, text) to authenticated;


-- Migration: 20261128150000_team_roles.sql
-- Perfis do espaço: Dono e Funcionário.
--
--   Dono (owner)         painel completo do espaço.
--   Funcionário (staff)  vê só a própria visão geral, a própria agenda e os próprios horários
--                        (sem editar). Continua podendo agendar como cliente.
--   Dono que também atende: owner + vínculo com um profissional ("Minha agenda").
--
-- O vínculo conta ↔ profissional fica em private.professional_accounts (não é público).
-- O dono pode criar a conta do funcionário com senha provisória (troca obrigatória
-- no primeiro acesso) ou ligar uma conta que já existe.

-- 1. Só dois perfis. Gestor vira Dono (mantém o que já fazia); Consulta vira Funcionário.
alter table public.establishment_members drop constraint if exists establishment_members_permission_check;
update public.establishment_members set permission = 'owner' where permission = 'manager';
update public.establishment_members set permission = 'staff' where permission = 'viewer';
alter table public.establishment_members
  add constraint establishment_members_permission_check check (permission in ('owner', 'staff'));

-- 2. Vínculo conta ↔ profissional.
create table private.professional_accounts (
  professional_id uuid primary key references public.professionals(id) on delete cascade,
  establishment_id uuid not null references public.establishments(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null,
  unique (establishment_id, user_id)
);
create index professional_accounts_user_idx on private.professional_accounts(user_id);
alter table private.professional_accounts enable row level security;
revoke all on private.professional_accounts from public, anon, authenticated;

-- 3. Regras de acesso.
create function private.is_space_owner(p_space uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and (private.is_admin() or exists (
    select 1 from public.establishment_members
    where establishment_id = p_space and user_id = auth.uid() and permission = 'owner'));
$$;

create function private.is_my_professional(p_professional uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and exists (
    select 1 from private.professional_accounts where professional_id = p_professional and user_id = auth.uid());
$$;

-- Escrita no painel: somente o dono (e a administração). Leitura: qualquer membro.
create or replace function private.can_access(p_space uuid, p_write boolean default false) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare v_member boolean;
begin
  if auth.uid() is null then return false; end if;
  if private.is_admin() then return true; end if;
  v_member := exists (
    select 1 from public.establishment_members
    where establishment_id = p_space and user_id = auth.uid()
      and (not p_write or permission = 'owner')
  );
  if v_member and p_write and not private.space_billing_ok(p_space) then
    raise exception 'O período de uso deste espaço terminou. Regularize a assinatura em Assinatura para voltar a editar.'
      using errcode = '42501';
  end if;
  return v_member;
end;
$$;

-- Agenda: o dono vê tudo; o funcionário só os próprios atendimentos.
drop policy calendar_read_member on public.calendar_entries;
create policy calendar_read_member on public.calendar_entries for select to authenticated
  using (private.is_space_owner(establishment_id) or private.is_my_professional(professional_id));

-- 4. Lista da agenda com filtro por profissional e restrição do funcionário.
drop function public.list_appointments(text, uuid, date, date, text, integer, integer);
drop function private.list_appointments(text, uuid, date, date, text, integer, integer);
create function private.list_appointments(p_scope text, p_space uuid, p_from date, p_to date, p_status text, p_limit integer, p_offset integer, p_professional uuid)
returns table (id uuid, establishment_id uuid, space_name text, professional_id uuid, professional_name text, customer_name text, customer_phone text, service_id uuid, service_name text, price_cents integer, starts_at timestamptz, ends_at timestamptz, status text, kind text, timezone text, total_count bigint)
language plpgsql stable security definer set search_path = '' as $$
declare v_all boolean := true;
begin
  if auth.uid() is null or p_scope not in ('admin', 'space', 'customer') or (p_scope = 'admin' and not private.is_admin())
    or (p_scope = 'space' and not private.can_access(p_space)) then
    raise exception 'Agenda não autorizada.' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    raise exception 'Selecione um período de até 366 dias.' using errcode = '22023';
  end if;
  if p_scope = 'space' then v_all := private.is_space_owner(p_space); end if;
  return query
  select ce.id, ce.establishment_id, e.name, ce.professional_id, p.display_name, coalesce(pr.display_name, 'Cliente'), pr.phone,
    ce.service_id, ce.service_name_snapshot, ce.price_cents_snapshot, ce.starts_at, ce.ends_at, ce.status, ce.kind, e.timezone, count(*) over ()
  from public.calendar_entries ce
  join public.establishments e on e.id = ce.establishment_id
  join public.professionals p on p.id = ce.professional_id
  left join public.profiles pr on pr.id = ce.customer_id
  where (p_scope = 'admin' or (p_scope = 'space' and ce.establishment_id = p_space) or (p_scope = 'customer' and ce.customer_id = auth.uid()))
    and (v_all or private.is_my_professional(ce.professional_id))
    and (p_professional is null or ce.professional_id = p_professional)
    and (ce.starts_at at time zone e.timezone)::date between p_from and p_to
    and (coalesce(p_status, '') = '' or ce.status = p_status)
  order by ce.starts_at desc, ce.id
  limit least(greatest(p_limit, 1), 50) offset least(greatest(p_offset, 0), 10000);
end;
$$;
create function public.list_appointments(p_scope text, p_space uuid, p_from date, p_to date, p_status text default '', p_limit integer default 20, p_offset integer default 0, p_professional uuid default null)
returns table (id uuid, establishment_id uuid, space_name text, professional_id uuid, professional_name text, customer_name text, customer_phone text, service_id uuid, service_name text, price_cents integer, starts_at timestamptz, ends_at timestamptz, status text, kind text, timezone text, total_count bigint)
language sql stable security invoker set search_path = '' as $$
  select * from private.list_appointments(p_scope, p_space, p_from, p_to, p_status, p_limit, p_offset, p_professional)
$$;

-- 5. Indicadores: funcionário vê só os próprios números.
create or replace function private.dashboard_metrics(p_space uuid, p_from date, p_to date) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_result jsonb; v_own boolean;
begin
  if (p_space is null and not private.is_admin()) or (p_space is not null and not private.can_access(p_space)) then
    raise exception 'Painel não autorizado.' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    raise exception 'Período inválido.' using errcode = '22023';
  end if;
  v_own := p_space is not null and not private.is_space_owner(p_space);
  with period as (
    select ce.* from public.calendar_entries ce join public.establishments e on e.id = ce.establishment_id
    where (p_space is null or ce.establishment_id = p_space) and ce.kind = 'appointment'
      and (not v_own or private.is_my_professional(ce.professional_id))
      and (ce.starts_at at time zone e.timezone)::date between p_from and p_to
  )
  select jsonb_build_object(
    'own', v_own,
    'spaces', (select count(*) from public.establishments where p_space is null or id = p_space),
    'pending_spaces', (select count(*) from public.establishments where review_status = 'pending' and (p_space is null or id = p_space)),
    'customers', case when p_space is null then (select count(*) from public.profiles) else (select count(distinct customer_id) from period) end,
    'services', (select count(*) from public.services where active and (p_space is null or establishment_id = p_space)),
    'professionals', (select count(*) from public.professionals where active and (p_space is null or establishment_id = p_space)),
    'appointments', count(*), 'confirmed', count(*) filter (where status = 'confirmed'),
    'completed', count(*) filter (where status = 'completed'), 'cancelled', count(*) filter (where status = 'cancelled'),
    'booked_cents', coalesce(sum(price_cents_snapshot) filter (where status in ('confirmed', 'completed')), 0),
    'completed_cents', coalesce(sum(price_cents_snapshot) filter (where status = 'completed'), 0),
    'daily', (select coalesce(jsonb_agg(jsonb_build_object('date', d.day::date, 'count',
        (select count(*) from period pp join public.establishments ee on ee.id = pp.establishment_id
         where (pp.starts_at at time zone ee.timezone)::date = d.day::date)) order by d.day), '[]'::jsonb)
      from generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') d(day))
  ) into v_result from period;
  return v_result;
end;
$$;

-- 6. Assinatura: só o dono vê cobrança e PIX.
create or replace function private.space_billing_info(p_space uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v jsonb;
begin
  if not private.is_space_owner(p_space) then raise exception 'Somente o dono do espaço vê a assinatura.' using errcode = '42501'; end if;
  select jsonb_build_object(
    'status', st.status, 'plan_status', st.plan_status, 'ends_at', st.ends_at, 'days_left', st.days_left,
    'blocked', st.blocked, 'trial_ends_at', sb.trial_ends_at, 'paid_until', sb.paid_until,
    'grace_days', s.grace_days, 'trial_days', s.trial_days, 'plan_name', s.plan_name,
    'price_cents', s.plan_price_cents, 'period_days', s.billing_period_days,
    'pix_key_type', s.pix_key_type, 'pix_key', s.pix_key, 'pix_holder', s.pix_holder, 'pix_city', s.pix_city,
    'payment_instructions', s.payment_instructions, 'support_contact', s.support_contact)
  into v
  from private.billing_state(p_space) st
  cross join private.platform_settings s
  left join private.space_billing sb on sb.establishment_id = p_space;
  return v;
end;
$$;

-- 7. Onde a pessoa trabalha (para montar o menu do painel).
create function private.my_work()
returns table (establishment_id uuid, establishment_name text, permission text, professional_id uuid, professional_name text)
language sql stable security definer set search_path = '' as $$
  select m.establishment_id, e.name, m.permission, pa.professional_id, p.display_name
  from public.establishment_members m
  join public.establishments e on e.id = m.establishment_id
  left join private.professional_accounts pa on pa.establishment_id = m.establishment_id and pa.user_id = m.user_id
  left join public.professionals p on p.id = pa.professional_id
  where m.user_id = auth.uid()
  order by e.name;
$$;
create function public.my_work()
returns table (establishment_id uuid, establishment_name text, permission text, professional_id uuid, professional_name text)
language sql stable security invoker set search_path = '' as $$ select * from private.my_work() $$;

-- 8. Equipe do espaço (para o dono).
create function private.team_members(p_space uuid)
returns table (user_id uuid, display_name text, email text, permission text, professional_id uuid, professional_name text, pending_password boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_space_owner(p_space) then raise exception 'Somente o dono vê a equipe.' using errcode = '42501'; end if;
  return query
  select m.user_id, pr.display_name, u.email::text, m.permission, pa.professional_id, p.display_name,
    coalesce((u.raw_user_meta_data ->> 'must_change_password')::boolean, false)
  from public.establishment_members m
  join auth.users u on u.id = m.user_id
  left join public.profiles pr on pr.id = m.user_id
  left join private.professional_accounts pa on pa.establishment_id = m.establishment_id and pa.user_id = m.user_id
  left join public.professionals p on p.id = pa.professional_id
  where m.establishment_id = p_space
  order by m.permission, pr.display_name
  limit 200;
end;
$$;
create function public.team_members(p_space uuid)
returns table (user_id uuid, display_name text, email text, permission text, professional_id uuid, professional_name text, pending_password boolean)
language sql stable security invoker set search_path = '' as $$ select * from private.team_members(p_space) $$;

-- 9. Dar acesso ao profissional: liga uma conta existente ou cria uma nova com senha provisória.
create function private.give_professional_access(p_professional uuid, p_email text, p_password text default null)
returns text language plpgsql security definer set search_path = '' as $$
declare
  v_space uuid;
  v_name text;
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_user uuid;
  v_old uuid;
  v_result text := 'linked';
begin
  select establishment_id, display_name into v_space, v_name from public.professionals where id = p_professional for update;
  if v_space is null then raise exception 'Profissional não encontrado.' using errcode = '22023'; end if;
  if not private.is_space_owner(v_space) or not private.can_access(v_space, true) then
    raise exception 'Somente o dono do espaço dá acesso à equipe.' using errcode = '42501';
  end if;
  if v_email !~ '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$' or char_length(v_email) > 254 then
    raise exception 'Informe um e-mail válido.' using errcode = '22023';
  end if;

  select id into v_user from auth.users where lower(email) = v_email;
  if v_user is null then
    if p_password is null or char_length(p_password) < 10 or char_length(p_password) > 72 then
      raise exception 'Este e-mail ainda não tem conta na Zelupia. Defina uma senha provisória com pelo menos 10 caracteres.'
        using errcode = '22023';
    end if;
    v_user := gen_random_uuid();
    -- Mesmo formato que o Supabase Auth grava no cadastro por e-mail (já confirmado).
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change_token_new, email_change,
      email_change_token_current, reauthentication_token, phone_change_token, phone_change)
    values ('00000000-0000-0000-0000-000000000000', v_user, 'authenticated', 'authenticated', v_email,
      extensions.crypt(p_password, extensions.gen_salt('bf')), now(),
      jsonb_build_object('provider', 'email', 'providers', jsonb_build_array('email')),
      jsonb_build_object('display_name', v_name, 'must_change_password', true, 'created_for_space', v_space),
      now(), now(), '', '', '', '', '', '', '', '');
    insert into auth.identities (id, provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), v_user::text, v_user,
      jsonb_build_object('sub', v_user::text, 'email', v_email, 'email_verified', true, 'phone_verified', false),
      'email', null, now(), now());
    v_result := 'created';
  end if;

  if exists (select 1 from private.professional_accounts where establishment_id = v_space and user_id = v_user and professional_id <> p_professional) then
    raise exception 'Esta conta já está ligada a outro profissional deste espaço.' using errcode = '22023';
  end if;

  -- Troca de conta: tira o acesso da anterior (se ela não for dona).
  select user_id into v_old from private.professional_accounts where professional_id = p_professional;
  if v_old is not null and v_old <> v_user then
    delete from private.professional_accounts where professional_id = p_professional;
    delete from public.establishment_members where establishment_id = v_space and user_id = v_old and permission = 'staff';
  end if;

  insert into private.professional_accounts (professional_id, establishment_id, user_id, created_by)
  values (p_professional, v_space, v_user, auth.uid())
  on conflict (professional_id) do nothing;
  insert into public.establishment_members (establishment_id, user_id, permission)
  values (v_space, v_user, 'staff')
  on conflict (establishment_id, user_id) do nothing; -- dono continua dono
  perform private.audit('team.access_' || v_result, p_professional, v_space);
  return v_result;
end;
$$;
create function public.give_professional_access(p_professional uuid, p_email text, p_password text default null)
returns text language sql security invoker set search_path = '' as $$
  select private.give_professional_access(p_professional, p_email, p_password)
$$;

-- 10. Remover o acesso (a conta continua existindo como cliente).
create function private.remove_professional_access(p_professional uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_space uuid; v_user uuid;
begin
  select establishment_id, user_id into v_space, v_user from private.professional_accounts where professional_id = p_professional;
  if v_space is null then return; end if;
  if not private.is_space_owner(v_space) then raise exception 'Somente o dono do espaço altera a equipe.' using errcode = '42501'; end if;
  delete from private.professional_accounts where professional_id = p_professional;
  delete from public.establishment_members where establishment_id = v_space and user_id = v_user and permission = 'staff';
  perform private.audit('team.access_removed', p_professional, v_space);
end;
$$;
create function public.remove_professional_access(p_professional uuid) returns void
language sql security invoker set search_path = '' as $$ select private.remove_professional_access(p_professional) $$;

-- 11. Formulário antigo de "Gestor/Consulta" deixa de existir.
drop function public.manage_member(uuid, text, text, boolean);
drop function private.manage_member(uuid, text, text, boolean);

-- Permissões explícitas.
revoke all on function
  private.is_space_owner(uuid), private.is_my_professional(uuid),
  private.list_appointments(text, uuid, date, date, text, integer, integer, uuid),
  public.list_appointments(text, uuid, date, date, text, integer, integer, uuid),
  private.my_work(), public.my_work(), private.team_members(uuid), public.team_members(uuid),
  private.give_professional_access(uuid, text, text), public.give_professional_access(uuid, text, text),
  private.remove_professional_access(uuid), public.remove_professional_access(uuid)
from public, anon, authenticated;
grant execute on function
  private.is_space_owner(uuid), private.is_my_professional(uuid),
  private.list_appointments(text, uuid, date, date, text, integer, integer, uuid),
  public.list_appointments(text, uuid, date, date, text, integer, integer, uuid),
  private.my_work(), public.my_work(), private.team_members(uuid), public.team_members(uuid),
  private.give_professional_access(uuid, text, text), public.give_professional_access(uuid, text, text),
  private.remove_professional_access(uuid), public.remove_professional_access(uuid)
to authenticated;


-- Migration: 20261128160000_space_address.sql
-- Endereço completo do espaço, validado por CEP (ViaCEP) e cidade oficial do IBGE.
-- O navegador consulta CEP/IBGE e envia o código IBGE do município; o banco confere
-- formato do CEP, a UF e se o código IBGE pertence à UF informada.

alter table public.establishments
  add column postal_code text check (postal_code is null or postal_code ~ '^\d{8}$'),
  add column ibge_code text check (ibge_code is null or ibge_code ~ '^\d{7}$'),
  add column street text check (street is null or char_length(btrim(street)) between 2 and 150),
  add column street_number text check (street_number is null or char_length(btrim(street_number)) between 1 and 20);
comment on column public.establishments.postal_code is 'CEP (só dígitos). Endereço comercial público do espaço.';
comment on column public.establishments.ibge_code is 'Código IBGE do município (7 dígitos).';

-- Código IBGE de cada UF (2 primeiros dígitos do código do município).
create function private.uf_ibge_prefix(p_uf text) returns text
language sql immutable set search_path = '' as $$
  select case upper(p_uf)
    when 'RO' then '11' when 'AC' then '12' when 'AM' then '13' when 'RR' then '14' when 'PA' then '15'
    when 'AP' then '16' when 'TO' then '17' when 'MA' then '21' when 'PI' then '22' when 'CE' then '23'
    when 'RN' then '24' when 'PB' then '25' when 'PE' then '26' when 'AL' then '27' when 'SE' then '28'
    when 'BA' then '29' when 'MG' then '31' when 'ES' then '32' when 'RJ' then '33' when 'SP' then '35'
    when 'PR' then '41' when 'SC' then '42' when 'RS' then '43' when 'MS' then '50' when 'MT' then '51'
    when 'GO' then '52' when 'DF' then '53' end;
$$;

create function private.save_space_address(
  p_space uuid, p_postal_code text, p_state text, p_city text, p_ibge text,
  p_neighborhood text, p_street text, p_number text
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_cep text := regexp_replace(coalesce(p_postal_code, ''), '\D', '', 'g');
  v_uf text := upper(btrim(coalesce(p_state, '')));
  v_prefix text := private.uf_ibge_prefix(v_uf);
begin
  if not private.can_access(p_space, true) then raise exception 'Sem permissão para alterar este espaço.' using errcode = '42501'; end if;
  if v_cep !~ '^\d{8}$' then raise exception 'Informe um CEP com 8 dígitos.' using errcode = '22023'; end if;
  if v_prefix is null then raise exception 'Estado (UF) inválido.' using errcode = '22023'; end if;
  if coalesce(p_ibge, '') !~ '^\d{7}$' or left(p_ibge, 2) <> v_prefix then
    raise exception 'Escolha a cidade na lista oficial do IBGE para o estado informado.' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_city, ''))) not between 2 and 100 then raise exception 'Cidade inválida.' using errcode = '22023'; end if;
  if char_length(btrim(coalesce(p_neighborhood, ''))) not between 2 and 100 then raise exception 'Informe o bairro.' using errcode = '22023'; end if;
  if char_length(btrim(coalesce(p_street, ''))) not between 2 and 150 then raise exception 'Informe a rua.' using errcode = '22023'; end if;
  if char_length(btrim(coalesce(p_number, ''))) not between 1 and 20 then raise exception 'Informe o número (ou S/N).' using errcode = '22023'; end if;
  update public.establishments set
    postal_code = v_cep, state_code = v_uf, city = btrim(p_city), ibge_code = p_ibge,
    neighborhood = btrim(p_neighborhood), street = btrim(p_street), street_number = btrim(p_number)
  where id = p_space;
  perform private.audit('space.address', p_space, p_space);
end;
$$;
create function public.save_space_address(
  p_space uuid, p_postal_code text, p_state text, p_city text, p_ibge text,
  p_neighborhood text, p_street text, p_number text
) returns void language sql security invoker set search_path = '' as $$
  select private.save_space_address(p_space, p_postal_code, p_state, p_city, p_ibge, p_neighborhood, p_street, p_number)
$$;

revoke all on function private.uf_ibge_prefix(text),
  private.save_space_address(uuid, text, text, text, text, text, text, text),
  public.save_space_address(uuid, text, text, text, text, text, text, text)
from public, anon, authenticated;
grant execute on function private.save_space_address(uuid, text, text, text, text, text, text, text),
  public.save_space_address(uuid, text, text, text, text, text, text, text)
to authenticated;


-- Migration: 20261128170000_avatars_and_space_payments.sql
-- 1) Foto de perfil da conta (cliente/funcionário), separada da foto de profissional do espaço.
-- 2) PIX de cada espaço com sinal (percentual antecipado) e confirmação manual pelo dono.

-- ========== Foto de perfil ==========
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 1048576, array['image/webp'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

-- Cada pessoa só envia/apaga arquivos na própria pasta: <user_id>/avatar-<uuid>.webp
create policy avatars_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'avatars'
  and name ~ '^[0-9a-f-]{36}/avatar-[0-9a-f-]{36}\.webp$'
  and split_part(name, '/', 1) = auth.uid()::text
);
create policy avatars_delete on storage.objects for delete to authenticated
using (bucket_id = 'avatars' and split_part(name, '/', 1) = auth.uid()::text);
create policy avatars_select on storage.objects for select to authenticated
using (bucket_id = 'avatars' and split_part(name, '/', 1) = auth.uid()::text);

alter table public.profiles
  add column avatar_path text,
  add constraint profiles_avatar_path_check check (
    avatar_path is null or (avatar_path ~ '^[0-9a-f-]{36}/avatar-[0-9a-f-]{36}\.webp$' and split_part(avatar_path, '/', 1) = id::text)
  );

create function private.set_my_avatar(p_path text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_old text;
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode = '42501'; end if;
  if p_path is not null then
    if p_path !~ ('^' || auth.uid()::text || '/avatar-[0-9a-f-]{36}\.webp$') then
      raise exception 'Arquivo inválido.' using errcode = '22023';
    end if;
    if not exists (select 1 from storage.objects where bucket_id = 'avatars' and name = p_path) then
      raise exception 'Envie a imagem antes de salvá-la.' using errcode = '22023';
    end if;
  end if;
  select avatar_path into v_old from public.profiles where id = auth.uid() for update;
  update public.profiles set avatar_path = p_path where id = auth.uid();
  return case when v_old is distinct from p_path then v_old end;
end;
$$;
create function public.set_my_avatar(p_path text) returns text
language sql security invoker set search_path = '' as $$ select private.set_my_avatar(p_path) $$;

-- my_work passa a trazer a foto do profissional (usada no painel do funcionário).
drop function public.my_work();
drop function private.my_work();
create function private.my_work()
returns table (establishment_id uuid, establishment_name text, permission text, professional_id uuid, professional_name text, professional_photo text)
language sql stable security definer set search_path = '' as $$
  select m.establishment_id, e.name, m.permission, pa.professional_id, p.display_name, p.photo_path
  from public.establishment_members m
  join public.establishments e on e.id = m.establishment_id
  left join private.professional_accounts pa on pa.establishment_id = m.establishment_id and pa.user_id = m.user_id
  left join public.professionals p on p.id = pa.professional_id
  where m.user_id = auth.uid()
  order by e.name;
$$;
create function public.my_work()
returns table (establishment_id uuid, establishment_name text, permission text, professional_id uuid, professional_name text, professional_photo text)
language sql stable security invoker set search_path = '' as $$ select * from private.my_work() $$;

-- ========== PIX do espaço ==========
create function private.pix_key_valid(p_type text, p_key text) returns boolean
language sql immutable set search_path = '' as $$
  select case p_type
    when 'cpf' then p_key ~ '^\d{11}$'
    when 'cnpj' then p_key ~ '^\d{14}$'
    when 'phone' then p_key ~ '^\+55\d{10,11}$'
    when 'email' then p_key ~ '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$' and char_length(p_key) <= 77
    when 'random' then p_key ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    else false end;
$$;

create table private.space_payment_settings (
  establishment_id uuid primary key references public.establishments(id) on delete cascade,
  enabled boolean not null default false,
  pix_key_type text not null default '' check (pix_key_type in ('', 'cpf', 'cnpj', 'email', 'phone', 'random')),
  pix_key text not null default '' check (char_length(pix_key) <= 77),
  pix_holder text not null default '' check (char_length(pix_holder) <= 25),
  pix_city text not null default '' check (char_length(pix_city) <= 15),
  -- Percentual pago no agendamento. 0 = sem divisão: o PIX cobra 100% antes.
  deposit_percent integer not null default 50 check (deposit_percent between 0 and 100),
  whatsapp text not null default '' check (whatsapp = '' or whatsapp ~ '^55\d{10,11}$'),
  instructions text not null default '' check (char_length(instructions) <= 500),
  updated_at timestamptz not null default now()
);
alter table private.space_payment_settings enable row level security;
revoke all on private.space_payment_settings from public, anon, authenticated;

create function private.space_payment_settings(p_space uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_space_owner(p_space) then raise exception 'Somente o dono do espaço vê a cobrança.' using errcode = '42501'; end if;
  return coalesce((select to_jsonb(s) - 'establishment_id' from private.space_payment_settings s where s.establishment_id = p_space),
    jsonb_build_object('enabled', false, 'pix_key_type', '', 'pix_key', '', 'pix_holder', '', 'pix_city', '',
      'deposit_percent', 50, 'whatsapp', '', 'instructions', ''));
end;
$$;
create function public.space_payment_settings(p_space uuid) returns jsonb
language sql stable security invoker set search_path = '' as $$ select private.space_payment_settings(p_space) $$;

create function private.save_space_payment_settings(
  p_space uuid, p_enabled boolean, p_pix_key_type text, p_pix_key text, p_pix_holder text, p_pix_city text,
  p_deposit_percent integer, p_whatsapp text, p_instructions text
) returns void language plpgsql security definer set search_path = '' as $$
declare v_key text := btrim(coalesce(p_pix_key, '')); v_whats text := regexp_replace(coalesce(p_whatsapp, ''), '\D', '', 'g');
begin
  if not private.is_space_owner(p_space) or not private.can_access(p_space, true) then
    raise exception 'Somente o dono do espaço altera a cobrança.' using errcode = '42501';
  end if;
  if v_whats <> '' and v_whats !~ '^55' then v_whats := '55' || v_whats; end if;
  if v_key <> '' and not private.pix_key_valid(p_pix_key_type, v_key) then
    raise exception 'Chave PIX inválida para o tipo escolhido.' using errcode = '22023';
  end if;
  if coalesce(p_enabled, false) and (v_key = '' or char_length(btrim(coalesce(p_pix_holder, ''))) < 2 or char_length(btrim(coalesce(p_pix_city, ''))) < 2) then
    raise exception 'Para cobrar pelo PIX, preencha a chave, o favorecido e a cidade.' using errcode = '22023';
  end if;
  if v_whats <> '' and v_whats !~ '^55\d{10,11}$' then raise exception 'WhatsApp inválido. Use DDD + número.' using errcode = '22023'; end if;
  if p_deposit_percent is null or p_deposit_percent not between 0 and 100 then raise exception 'Percentual de 0 a 100.' using errcode = '22023'; end if;
  insert into private.space_payment_settings as s (establishment_id, enabled, pix_key_type, pix_key, pix_holder, pix_city, deposit_percent, whatsapp, instructions, updated_at)
  values (p_space, coalesce(p_enabled, false), case when v_key = '' then '' else p_pix_key_type end, v_key,
    left(btrim(coalesce(p_pix_holder, '')), 25), left(btrim(coalesce(p_pix_city, '')), 15), p_deposit_percent, v_whats,
    left(coalesce(p_instructions, ''), 500), now())
  on conflict (establishment_id) do update set enabled = excluded.enabled, pix_key_type = excluded.pix_key_type,
    pix_key = excluded.pix_key, pix_holder = excluded.pix_holder, pix_city = excluded.pix_city,
    deposit_percent = excluded.deposit_percent, whatsapp = excluded.whatsapp, instructions = excluded.instructions,
    updated_at = now();
  perform private.audit('payment.settings', p_space, p_space);
end;
$$;
create function public.save_space_payment_settings(
  p_space uuid, p_enabled boolean, p_pix_key_type text, p_pix_key text, p_pix_holder text, p_pix_city text,
  p_deposit_percent integer, p_whatsapp text, p_instructions text
) returns void language sql security invoker set search_path = '' as $$
  select private.save_space_payment_settings(p_space, p_enabled, p_pix_key_type, p_pix_key, p_pix_holder, p_pix_city, p_deposit_percent, p_whatsapp, p_instructions)
$$;

-- Dados de pagamento que o cliente vê (só quando o espaço cobra pelo PIX).
create function private.booking_payment_info(p_space uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select case when auth.uid() is null then null else (
    select jsonb_build_object('enabled', true, 'pix_key_type', s.pix_key_type, 'pix_key', s.pix_key, 'pix_holder', s.pix_holder,
      'pix_city', s.pix_city, 'deposit_percent', s.deposit_percent, 'whatsapp', s.whatsapp, 'instructions', s.instructions)
    from private.space_payment_settings s
    where s.establishment_id = p_space and s.enabled and s.pix_key <> '') end;
$$;
create function public.booking_payment_info(p_space uuid) returns jsonb
language sql stable security invoker set search_path = '' as $$ select private.booking_payment_info(p_space) $$;

-- Pagamento de cada agendamento.
alter table public.calendar_entries
  add column payment_status text check (payment_status in ('pending', 'paid')),
  add column payment_due_cents integer check (payment_due_cents >= 0),
  add column payment_claimed_at timestamptz,
  add column payment_confirmed_at timestamptz;

create or replace function private.book_checked(p_professional uuid, p_service uuid, p_starts_at timestamptz, p_key uuid, p_expected_price integer, p_expected_duration integer)
returns uuid language plpgsql security definer set search_path = '' as $$
declare s public.services; v_id uuid; v_pay private.space_payment_settings;
begin
  if auth.uid() is null or p_key is null then raise exception 'Entre na sua conta para agendar.' using errcode = '42501'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text || p_key::text, 0));
  if exists (select 1 from public.calendar_entries where customer_id = auth.uid() and idempotency_key = p_key) then
    return private.book_appointment(p_professional, p_service, p_starts_at, p_key);
  end if;
  if not private.space_billing_ok((select establishment_id from public.professionals where id = p_professional)) then
    raise exception 'Este espaço não está recebendo agendamentos no momento.' using errcode = '22023';
  end if;
  perform 1 from public.professionals where id = p_professional for update;
  select * into s from public.services where id = p_service for share;
  if s.id is null or p_expected_price is distinct from s.price_cents or p_expected_duration is distinct from s.duration_minutes + s.buffer_minutes then
    raise exception 'O preço ou a duração mudou. Atualize os serviços antes de confirmar.' using errcode = '22023';
  end if;
  v_id := private.book_appointment(p_professional, p_service, p_starts_at, p_key);
  -- Espaço que cobra pelo PIX: o horário fica reservado aguardando o pagamento.
  select * into v_pay from private.space_payment_settings where establishment_id = s.establishment_id and enabled and pix_key <> '';
  if v_pay.establishment_id is not null and s.price_cents > 0 then
    update public.calendar_entries set payment_status = 'pending',
      payment_due_cents = case when v_pay.deposit_percent in (0, 100) then s.price_cents
        else round(s.price_cents * v_pay.deposit_percent / 100.0)::integer end
    where id = v_id and payment_status is null;
  end if;
  return v_id;
end;
$$;

create function private.claim_payment(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.calendar_entries set payment_claimed_at = coalesce(payment_claimed_at, now())
  where id = p_id and customer_id = auth.uid() and payment_status = 'pending';
  if not found then raise exception 'Agendamento não encontrado ou já pago.' using errcode = '22023'; end if;
end;
$$;
create function public.claim_payment(p_id uuid) returns void
language sql security invoker set search_path = '' as $$ select private.claim_payment(p_id) $$;

create function private.mark_payment(p_id uuid, p_paid boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_space uuid;
begin
  select establishment_id into v_space from public.calendar_entries where id = p_id and payment_status is not null for update;
  if v_space is null then raise exception 'Este agendamento não tem pagamento pelo PIX.' using errcode = '22023'; end if;
  if not private.is_space_owner(v_space) or not private.can_access(v_space, true) then
    raise exception 'Somente o dono do espaço confirma pagamentos.' using errcode = '42501';
  end if;
  update public.calendar_entries set
    payment_status = case when p_paid then 'paid' else 'pending' end,
    payment_confirmed_at = case when p_paid then now() end
  where id = p_id;
  perform private.audit(case when p_paid then 'payment.confirmed' else 'payment.reopened' end, p_id, v_space);
end;
$$;
create function public.mark_payment(p_id uuid, p_paid boolean) returns void
language sql security invoker set search_path = '' as $$ select private.mark_payment(p_id, p_paid) $$;

-- Agenda com os dados de pagamento.
drop function public.list_appointments(text, uuid, date, date, text, integer, integer, uuid);
drop function private.list_appointments(text, uuid, date, date, text, integer, integer, uuid);
create function private.list_appointments(p_scope text, p_space uuid, p_from date, p_to date, p_status text, p_limit integer, p_offset integer, p_professional uuid)
returns table (id uuid, establishment_id uuid, space_name text, professional_id uuid, professional_name text, customer_name text, customer_phone text, service_id uuid, service_name text, price_cents integer, starts_at timestamptz, ends_at timestamptz, status text, kind text, timezone text,
  payment_status text, payment_due_cents integer, payment_claimed_at timestamptz, total_count bigint)
language plpgsql stable security definer set search_path = '' as $$
declare v_all boolean := true;
begin
  if auth.uid() is null or p_scope not in ('admin', 'space', 'customer') or (p_scope = 'admin' and not private.is_admin())
    or (p_scope = 'space' and not private.can_access(p_space)) then
    raise exception 'Agenda não autorizada.' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    raise exception 'Selecione um período de até 366 dias.' using errcode = '22023';
  end if;
  if p_scope = 'space' then v_all := private.is_space_owner(p_space); end if;
  return query
  select ce.id, ce.establishment_id, e.name, ce.professional_id, p.display_name, coalesce(pr.display_name, 'Cliente'), pr.phone,
    ce.service_id, ce.service_name_snapshot, ce.price_cents_snapshot, ce.starts_at, ce.ends_at, ce.status, ce.kind, e.timezone,
    ce.payment_status, ce.payment_due_cents, ce.payment_claimed_at, count(*) over ()
  from public.calendar_entries ce
  join public.establishments e on e.id = ce.establishment_id
  join public.professionals p on p.id = ce.professional_id
  left join public.profiles pr on pr.id = ce.customer_id
  where (p_scope = 'admin' or (p_scope = 'space' and ce.establishment_id = p_space) or (p_scope = 'customer' and ce.customer_id = auth.uid()))
    and (v_all or private.is_my_professional(ce.professional_id))
    and (p_professional is null or ce.professional_id = p_professional)
    and (ce.starts_at at time zone e.timezone)::date between p_from and p_to
    and (coalesce(p_status, '') = '' or ce.status = p_status or (p_status = 'payment_pending' and ce.payment_status = 'pending' and ce.status = 'confirmed'))
  order by ce.starts_at desc, ce.id
  limit least(greatest(p_limit, 1), 50) offset least(greatest(p_offset, 0), 10000);
end;
$$;
create function public.list_appointments(p_scope text, p_space uuid, p_from date, p_to date, p_status text default '', p_limit integer default 20, p_offset integer default 0, p_professional uuid default null)
returns table (id uuid, establishment_id uuid, space_name text, professional_id uuid, professional_name text, customer_name text, customer_phone text, service_id uuid, service_name text, price_cents integer, starts_at timestamptz, ends_at timestamptz, status text, kind text, timezone text,
  payment_status text, payment_due_cents integer, payment_claimed_at timestamptz, total_count bigint)
language sql stable security invoker set search_path = '' as $$
  select * from private.list_appointments(p_scope, p_space, p_from, p_to, p_status, p_limit, p_offset, p_professional)
$$;

-- Permissões explícitas.
revoke all on function
  private.set_my_avatar(text), public.set_my_avatar(text), private.my_work(), public.my_work(),
  private.pix_key_valid(text, text),
  private.space_payment_settings(uuid), public.space_payment_settings(uuid),
  private.save_space_payment_settings(uuid, boolean, text, text, text, text, integer, text, text),
  public.save_space_payment_settings(uuid, boolean, text, text, text, text, integer, text, text),
  private.booking_payment_info(uuid), public.booking_payment_info(uuid),
  private.claim_payment(uuid), public.claim_payment(uuid), private.mark_payment(uuid, boolean), public.mark_payment(uuid, boolean),
  private.list_appointments(text, uuid, date, date, text, integer, integer, uuid),
  public.list_appointments(text, uuid, date, date, text, integer, integer, uuid)
from public, anon, authenticated;
grant execute on function
  private.set_my_avatar(text), public.set_my_avatar(text), private.my_work(), public.my_work(),
  private.space_payment_settings(uuid), public.space_payment_settings(uuid),
  private.save_space_payment_settings(uuid, boolean, text, text, text, text, integer, text, text),
  public.save_space_payment_settings(uuid, boolean, text, text, text, text, integer, text, text),
  private.booking_payment_info(uuid), public.booking_payment_info(uuid),
  private.claim_payment(uuid), public.claim_payment(uuid), private.mark_payment(uuid, boolean), public.mark_payment(uuid, boolean),
  private.list_appointments(text, uuid, date, date, text, integer, integer, uuid),
  public.list_appointments(text, uuid, date, date, text, integer, integer, uuid)
to authenticated;


-- Migration: 20261129100000_session_security.sql
-- Segurança de sessão.
--  1) Ações sensíveis (PIX, equipe, assinaturas) exigem senha confirmada nos últimos 10 minutos.
--     Conferido no próprio token (claim "amr"), então vale mesmo fora do app.
--  2) Verificação em duas etapas: quem ativou só tem acesso de dono/funcionário/administração
--     com o token em nível aal2 (senha + código).
--  3) Senhas criadas pelo banco (conta do funcionário) seguem a regra de senha forte.

-- Última autenticação forte (senha ou código) do token atual, em segundos desde 1970.
create function private.last_strong_auth() returns bigint
language sql stable security definer set search_path = '' as $$
  select max((item ->> 'timestamp')::bigint)
  from jsonb_array_elements(coalesce(auth.jwt() -> 'amr', '[]'::jsonb)) item
  where item ->> 'method' in ('password', 'totp', 'otp', 'recovery');
$$;

create function private.require_recent_auth() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode = '42501'; end if;
  if coalesce(private.last_strong_auth(), 0) < extract(epoch from now()) - 600 then
    raise exception 'REAUTH_REQUIRED: confirme sua senha para continuar.' using errcode = '42501';
  end if;
end;
$$;

-- Duas etapas: se a pessoa tem um fator verificado, o token precisa estar em aal2.
create function private.mfa_ok() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is null
    or coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
    or not exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified');
$$;

create function private.require_strong_password(p_password text) returns void
language plpgsql immutable set search_path = '' as $$
begin
  if p_password is not null and (char_length(p_password) < 10 or p_password !~ '[a-z]' or p_password !~ '[A-Z]' or p_password !~ '[0-9]') then
    raise exception 'A senha precisa ter pelo menos 10 caracteres, com letra maiúscula, letra minúscula e número.' using errcode = '22023';
  end if;
end;
$$;

create or replace function private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and private.mfa_ok()
    and exists (select 1 from private.platform_admins where user_id = auth.uid());
$$;

create or replace function private.is_space_owner(p_space uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and (private.is_admin() or (private.mfa_ok() and exists (
    select 1 from public.establishment_members
    where establishment_id = p_space and user_id = auth.uid() and permission = 'owner')));
$$;

create or replace function private.is_my_professional(p_professional uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and private.mfa_ok() and exists (
    select 1 from private.professional_accounts where professional_id = p_professional and user_id = auth.uid());
$$;

create or replace function private.can_access(p_space uuid, p_write boolean default false) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare v_member boolean;
begin
  if auth.uid() is null then return false; end if;
  if private.is_admin() then return true; end if;
  if not private.mfa_ok() then return false; end if;
  v_member := exists (
    select 1 from public.establishment_members
    where establishment_id = p_space and user_id = auth.uid()
      and (not p_write or permission = 'owner')
  );
  if v_member and p_write and not private.space_billing_ok(p_space) then
    raise exception 'O período de uso deste espaço terminou. Regularize a assinatura em Assinatura para voltar a editar.'
      using errcode = '42501';
  end if;
  return v_member;
end;
$$;

-- Ações sensíveis: senha confirmada há no máximo 10 minutos.
create or replace function public.save_space_payment_settings(
  p_space uuid, p_enabled boolean, p_pix_key_type text, p_pix_key text, p_pix_holder text, p_pix_city text,
  p_deposit_percent integer, p_whatsapp text, p_instructions text
) returns void language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.save_space_payment_settings(p_space, p_enabled, p_pix_key_type, p_pix_key, p_pix_holder, p_pix_city, p_deposit_percent, p_whatsapp, p_instructions);
$$;

create or replace function public.admin_save_platform_settings(
  p_trial_days integer, p_grace_days integer, p_plan_name text, p_price_cents integer, p_period_days integer,
  p_pix_key_type text, p_pix_key text, p_pix_holder text, p_pix_city text, p_instructions text, p_support text
) returns void language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.admin_save_platform_settings(p_trial_days, p_grace_days, p_plan_name, p_price_cents, p_period_days,
    p_pix_key_type, p_pix_key, p_pix_holder, p_pix_city, p_instructions, p_support);
$$;

create or replace function public.admin_set_billing(p_space uuid, p_action text, p_days integer default null, p_until date default null, p_note text default '')
returns void language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.admin_set_billing(p_space, p_action, p_days, p_until, p_note);
$$;

create or replace function public.give_professional_access(p_professional uuid, p_email text, p_password text default null)
returns text language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.require_strong_password(p_password);
  select private.give_professional_access(p_professional, p_email, p_password);
$$;

create or replace function public.remove_professional_access(p_professional uuid) returns void
language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.remove_professional_access(p_professional);
$$;

revoke all on function private.last_strong_auth(), private.require_recent_auth(), private.mfa_ok(),
  private.require_strong_password(text) from public, anon, authenticated;
grant execute on function private.require_recent_auth(), private.require_strong_password(text), private.mfa_ok()
  to authenticated;
grant execute on function private.mfa_ok() to anon;


-- Migration: 20261129110000_login_lockout.sql
-- Bloqueio por tentativas: 5 senhas erradas seguidas na mesma conta bloqueiam o login por 2 minutos.
-- Feito pelo hook "Password Verification Attempt" do Supabase Auth: roda no servidor de login,
-- então vale para qualquer tentativa (app, API ou script). Ver [auth.hook.password_verification_attempt].

create table private.login_attempts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  failures integer not null default 0,
  last_failure_at timestamptz,
  locked_until timestamptz
);
alter table private.login_attempts enable row level security;
revoke all on private.login_attempts from public, anon, authenticated;

create function private.hook_password_verification_attempt(event jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := (event ->> 'user_id')::uuid;
  v_valid boolean := coalesce((event ->> 'valid')::boolean, false);
  v_row private.login_attempts;
  v_max constant integer := 5;
  v_lock constant interval := interval '2 minutes';
  v_window constant interval := interval '15 minutes'; -- erros dentro desta janela somam
begin
  select * into v_row from private.login_attempts where user_id = v_user for update;

  -- Conta bloqueada: recusa mesmo com a senha certa até o fim do bloqueio (2 minutos).
  if v_row.locked_until is not null and v_row.locked_until > now() then
    return jsonb_build_object(
      'decision', 'reject',
      'message', 'Muitas tentativas de senha. Por segurança, esta conta está bloqueada por 2 minutos. Tente de novo em seguida.',
      'should_logout_user', false);
  end if;

  if v_valid then
    delete from private.login_attempts where user_id = v_user;
    return jsonb_build_object('decision', 'continue');
  end if;

  -- Senha errada: conta a falha (zera a contagem se a última foi há mais de 15 minutos ou após um bloqueio).
  insert into private.login_attempts (user_id, failures, last_failure_at, locked_until)
  values (v_user, 1, now(), null)
  on conflict (user_id) do update set
    failures = case
      when private.login_attempts.last_failure_at < now() - v_window or private.login_attempts.locked_until is not null then 1
      else private.login_attempts.failures + 1 end,
    last_failure_at = now(),
    locked_until = null
  returning * into v_row;

  if v_row.failures >= v_max then
    update private.login_attempts set locked_until = now() + v_lock where user_id = v_user;
    return jsonb_build_object(
      'decision', 'reject',
      'message', 'Muitas tentativas de senha. Por segurança, esta conta está bloqueada por 2 minutos. Tente de novo em seguida.',
      'should_logout_user', false);
  end if;
  return jsonb_build_object('decision', 'continue');
end;
$$;

-- Só o servidor de login (supabase_auth_admin) chama o hook (no schema private, fora da API).
grant usage on schema private to supabase_auth_admin;
grant select, insert, update, delete on private.login_attempts to supabase_auth_admin;
revoke all on function private.hook_password_verification_attempt(jsonb) from public, anon, authenticated;
grant execute on function private.hook_password_verification_attempt(jsonb) to supabase_auth_admin;


-- Migration: 20261129120000_work_agenda.sql
-- "Minha agenda" de quem trabalha em mais de um espaço: escopo 'work' traz os atendimentos
-- de todos os profissionais ligados à conta (private.professional_accounts), em qualquer espaço.
create or replace function private.list_appointments(p_scope text, p_space uuid, p_from date, p_to date, p_status text, p_limit integer, p_offset integer, p_professional uuid)
returns table (id uuid, establishment_id uuid, space_name text, professional_id uuid, professional_name text, customer_name text, customer_phone text, service_id uuid, service_name text, price_cents integer, starts_at timestamptz, ends_at timestamptz, status text, kind text, timezone text,
  payment_status text, payment_due_cents integer, payment_claimed_at timestamptz, total_count bigint)
language plpgsql stable security definer set search_path = '' as $$
declare v_all boolean := true;
begin
  if auth.uid() is null or p_scope not in ('admin', 'space', 'customer', 'work') or (p_scope = 'admin' and not private.is_admin())
    or (p_scope = 'space' and not private.can_access(p_space)) then
    raise exception 'Agenda não autorizada.' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    raise exception 'Selecione um período de até 366 dias.' using errcode = '22023';
  end if;
  if p_scope = 'space' then v_all := private.is_space_owner(p_space); end if;
  return query
  select ce.id, ce.establishment_id, e.name, ce.professional_id, p.display_name, coalesce(pr.display_name, 'Cliente'), pr.phone,
    ce.service_id, ce.service_name_snapshot, ce.price_cents_snapshot, ce.starts_at, ce.ends_at, ce.status, ce.kind, e.timezone,
    ce.payment_status, ce.payment_due_cents, ce.payment_claimed_at, count(*) over ()
  from public.calendar_entries ce
  join public.establishments e on e.id = ce.establishment_id
  join public.professionals p on p.id = ce.professional_id
  left join public.profiles pr on pr.id = ce.customer_id
  where (p_scope = 'admin' or (p_scope = 'space' and ce.establishment_id = p_space) or (p_scope = 'customer' and ce.customer_id = auth.uid())
      or (p_scope = 'work' and private.is_my_professional(ce.professional_id)))
    and (v_all or private.is_my_professional(ce.professional_id))
    and (p_professional is null or ce.professional_id = p_professional)
    and (ce.starts_at at time zone e.timezone)::date between p_from and p_to
    and (coalesce(p_status, '') = '' or ce.status = p_status or (p_status = 'payment_pending' and ce.payment_status = 'pending' and ce.status = 'confirmed'))
  order by ce.starts_at desc, ce.id
  limit least(greatest(p_limit, 1), 50) offset least(greatest(p_offset, 0), 10000);
end;
$$;


-- Migration: 20261129130000_hours_conflict_across_spaces.sql
-- Uma mesma pessoa pode trabalhar em vários espaços (um profissional por espaço,
-- ligados à mesma conta em private.professional_accounts). O expediente de um
-- espaço não pode coincidir com o de outro: a pessoa não está em dois lugares ao mesmo tempo.
-- A regra vale ao salvar horários, ao ligar a conta a um novo espaço e ao reativar o profissional.
-- Profissionais inativos não contam (não recebem reservas).

create function private.weekday_label(p_weekday integer)
returns text language sql immutable set search_path = '' as $$
  select (array['domingo','segunda-feira','terça-feira','quarta-feira','quinta-feira','sexta-feira','sábado'])[p_weekday + 1];
$$;

create function private.minute_label(p_minute integer)
returns text language sql immutable set search_path = '' as $$
  select lpad((p_minute / 60)::text, 2, '0') || ':' || lpad((p_minute % 60)::text, 2, '0');
$$;

-- Confere todo o expediente do profissional contra os outros vínculos da mesma conta.
create function private.assert_no_hours_conflict(p_professional uuid)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid;
  v_conflict record;
begin
  select user_id into v_user from private.professional_accounts where professional_id = p_professional;
  if v_user is null then
    return;
  end if;
  if not coalesce((select active from public.professionals where id = p_professional), false) then
    return;
  end if;
  -- Serializa alterações da mesma pessoa feitas ao mesmo tempo em espaços diferentes.
  perform pg_advisory_xact_lock(hashtextextended('hours:' || v_user::text, 0));

  select e.name, w.weekday, w.start_minute, w.end_minute
    into v_conflict
  from public.weekly_availability mine
  join private.professional_accounts pa on pa.user_id = v_user and pa.professional_id <> p_professional
  join public.professionals p on p.id = pa.professional_id and p.active
  join public.weekly_availability w on w.professional_id = pa.professional_id
    and w.weekday = mine.weekday
    and w.start_minute < mine.end_minute
    and mine.start_minute < w.end_minute
  join public.establishments e on e.id = w.establishment_id
  where mine.professional_id = p_professional
  order by w.weekday, w.start_minute
  limit 1;

  if found then
    raise exception 'Conflito de horário: esta pessoa já tem expediente em "%" na % das % às %. Escolha outro horário.',
      v_conflict.name, private.weekday_label(v_conflict.weekday),
      private.minute_label(v_conflict.start_minute), private.minute_label(v_conflict.end_minute)
      using errcode = 'P0001';
  end if;
end;
$$;

create function private.check_hours_on_availability()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_no_hours_conflict(new.professional_id);
  return null;
end;
$$;

create function private.check_hours_on_account()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_no_hours_conflict(new.professional_id);
  return null;
end;
$$;

create function private.check_hours_on_reactivation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_no_hours_conflict(new.id);
  return null;
end;
$$;

revoke all on function private.weekday_label(integer), private.minute_label(integer),
  private.assert_no_hours_conflict(uuid), private.check_hours_on_availability(),
  private.check_hours_on_account(), private.check_hours_on_reactivation()
  from public, anon, authenticated;

create trigger weekly_availability_no_conflict
after insert or update on public.weekly_availability
for each row execute function private.check_hours_on_availability();

create trigger professional_accounts_no_conflict
after insert or update of user_id, professional_id on private.professional_accounts
for each row execute function private.check_hours_on_account();

create trigger professionals_reactivation_no_conflict
after update of active on public.professionals
for each row when (new.active and not old.active)
execute function private.check_hours_on_reactivation();


-- Migration: 20261129140000_customer_payments_admin_gate.sql
-- Pagamento dos clientes pelo PIX passa a depender de liberação da administração.
-- Nada é apagado: as configurações já feitas pelos donos ficam guardadas e voltam
-- a valer quando a administração habilitar o espaço.
-- Enquanto não habilitado: o dono não configura, o cliente não vê PIX e a reserva
-- é confirmada normalmente, sem pagamento pendente.

alter table private.space_payment_settings
  add column allowed boolean not null default false,
  add column allowed_at timestamptz,
  add column allowed_by uuid references auth.users(id) on delete set null;

-- Reservas que aguardavam pagamento viram confirmadas normais.
update public.calendar_entries
set payment_status = null, payment_due_cents = null, payment_claimed_at = null
where payment_status = 'pending';

create function private.payments_allowed(p_space uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select allowed from private.space_payment_settings where establishment_id = p_space), false);
$$;

-- Painel do espaço: se o item de cobrança aparece.
create function private.space_payments_allowed(p_space uuid) returns boolean
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.can_access(p_space) then raise exception 'Sem acesso a este espaço.' using errcode = '42501'; end if;
  return private.payments_allowed(p_space);
end;
$$;
create function public.space_payments_allowed(p_space uuid) returns boolean
language sql stable security invoker set search_path = '' as $$ select private.space_payments_allowed(p_space) $$;

create or replace function private.space_payment_settings(p_space uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_space_owner(p_space) then raise exception 'Somente o dono do espaço vê a cobrança.' using errcode = '42501'; end if;
  if not private.payments_allowed(p_space) then
    raise exception 'O pagamento pelo PIX ainda não foi liberado para este espaço.' using errcode = '42501';
  end if;
  return (select to_jsonb(s) - 'establishment_id' - 'allowed' - 'allowed_at' - 'allowed_by'
      from private.space_payment_settings s where s.establishment_id = p_space);
end;
$$;

create or replace function private.save_space_payment_settings(
  p_space uuid, p_enabled boolean, p_pix_key_type text, p_pix_key text, p_pix_holder text, p_pix_city text,
  p_deposit_percent integer, p_whatsapp text, p_instructions text
) returns void language plpgsql security definer set search_path = '' as $$
declare v_key text := btrim(coalesce(p_pix_key, '')); v_whats text := regexp_replace(coalesce(p_whatsapp, ''), '\D', '', 'g');
begin
  if not private.is_space_owner(p_space) or not private.can_access(p_space, true) then
    raise exception 'Somente o dono do espaço altera a cobrança.' using errcode = '42501';
  end if;
  if not private.payments_allowed(p_space) then
    raise exception 'O pagamento pelo PIX ainda não foi liberado para este espaço.' using errcode = '42501';
  end if;
  if v_whats <> '' and v_whats !~ '^55' then v_whats := '55' || v_whats; end if;
  if v_key <> '' and not private.pix_key_valid(p_pix_key_type, v_key) then
    raise exception 'Chave PIX inválida para o tipo escolhido.' using errcode = '22023';
  end if;
  if coalesce(p_enabled, false) and (v_key = '' or char_length(btrim(coalesce(p_pix_holder, ''))) < 2 or char_length(btrim(coalesce(p_pix_city, ''))) < 2) then
    raise exception 'Para cobrar pelo PIX, preencha a chave, o favorecido e a cidade.' using errcode = '22023';
  end if;
  if v_whats <> '' and v_whats !~ '^55\d{10,11}$' then raise exception 'WhatsApp inválido. Use DDD + número.' using errcode = '22023'; end if;
  if p_deposit_percent is null or p_deposit_percent not between 0 and 100 then raise exception 'Percentual de 0 a 100.' using errcode = '22023'; end if;
  update private.space_payment_settings set enabled = coalesce(p_enabled, false),
    pix_key_type = case when v_key = '' then '' else p_pix_key_type end, pix_key = v_key,
    pix_holder = left(btrim(coalesce(p_pix_holder, '')), 25), pix_city = left(btrim(coalesce(p_pix_city, '')), 15),
    deposit_percent = p_deposit_percent, whatsapp = v_whats, instructions = left(coalesce(p_instructions, ''), 500),
    updated_at = now()
  where establishment_id = p_space;
  perform private.audit('payment.settings', p_space, p_space);
end;
$$;

-- Cliente só vê o PIX de espaço liberado e com a cobrança ligada.
create or replace function private.booking_payment_info(p_space uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select case when auth.uid() is null then null else (
    select jsonb_build_object('enabled', true, 'pix_key_type', s.pix_key_type, 'pix_key', s.pix_key, 'pix_holder', s.pix_holder,
      'pix_city', s.pix_city, 'deposit_percent', s.deposit_percent, 'whatsapp', s.whatsapp, 'instructions', s.instructions)
    from private.space_payment_settings s
    where s.establishment_id = p_space and s.allowed and s.enabled and s.pix_key <> '') end;
$$;

create or replace function private.book_checked(p_professional uuid, p_service uuid, p_starts_at timestamptz, p_key uuid, p_expected_price integer, p_expected_duration integer)
returns uuid language plpgsql security definer set search_path = '' as $$
declare s public.services; v_id uuid; v_pay private.space_payment_settings;
begin
  if auth.uid() is null or p_key is null then raise exception 'Entre na sua conta para agendar.' using errcode = '42501'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text || p_key::text, 0));
  if exists (select 1 from public.calendar_entries where customer_id = auth.uid() and idempotency_key = p_key) then
    return private.book_appointment(p_professional, p_service, p_starts_at, p_key);
  end if;
  if not private.space_billing_ok((select establishment_id from public.professionals where id = p_professional)) then
    raise exception 'Este espaço não está recebendo agendamentos no momento.' using errcode = '22023';
  end if;
  perform 1 from public.professionals where id = p_professional for update;
  select * into s from public.services where id = p_service for share;
  if s.id is null or p_expected_price is distinct from s.price_cents or p_expected_duration is distinct from s.duration_minutes + s.buffer_minutes then
    raise exception 'O preço ou a duração mudou. Atualize os serviços antes de confirmar.' using errcode = '22023';
  end if;
  v_id := private.book_appointment(p_professional, p_service, p_starts_at, p_key);
  -- Espaço liberado que cobra pelo PIX: o horário fica reservado aguardando o pagamento.
  select * into v_pay from private.space_payment_settings
  where establishment_id = s.establishment_id and allowed and enabled and pix_key <> '';
  if v_pay.establishment_id is not null and s.price_cents > 0 then
    update public.calendar_entries set payment_status = 'pending',
      payment_due_cents = case when v_pay.deposit_percent in (0, 100) then s.price_cents
        else round(s.price_cents * v_pay.deposit_percent / 100.0)::integer end
    where id = v_id and payment_status is null;
  end if;
  return v_id;
end;
$$;

create or replace function private.mark_payment(p_id uuid, p_paid boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_space uuid;
begin
  select establishment_id into v_space from public.calendar_entries where id = p_id and payment_status is not null for update;
  if v_space is null then raise exception 'Este agendamento não tem pagamento pelo PIX.' using errcode = '22023'; end if;
  if not private.is_space_owner(v_space) or not private.can_access(v_space, true) then
    raise exception 'Somente o dono do espaço confirma pagamentos.' using errcode = '42501';
  end if;
  if not private.payments_allowed(v_space) then
    raise exception 'O pagamento pelo PIX não está liberado para este espaço.' using errcode = '42501';
  end if;
  update public.calendar_entries set
    payment_status = case when p_paid then 'paid' else 'pending' end,
    payment_confirmed_at = case when p_paid then now() end
  where id = p_id;
  perform private.audit(case when p_paid then 'payment.confirmed' else 'payment.reopened' end, p_id, v_space);
end;
$$;

-- Administração: espaços e liberação do PIX para clientes.
create function private.admin_payment_spaces(p_query text, p_allowed text, p_limit integer, p_offset integer)
returns table (id uuid, name text, city text, owner_name text, owner_email text, allowed boolean,
  configured boolean, enabled boolean, allowed_at timestamptz, total_count bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  return query
  with rows as (
    select e.id, e.name, e.city,
      (select p.display_name from public.establishment_members m join public.profiles p on p.id = m.user_id
        where m.establishment_id = e.id and m.permission = 'owner' order by m.created_at limit 1) as owner_name,
      (select u.email::text from public.establishment_members m join auth.users u on u.id = m.user_id
        where m.establishment_id = e.id and m.permission = 'owner' order by m.created_at limit 1) as owner_email,
      coalesce(s.allowed, false) as allowed, coalesce(s.pix_key, '') <> '' as configured,
      coalesce(s.enabled, false) as enabled, s.allowed_at
    from public.establishments e
    left join private.space_payment_settings s on s.establishment_id = e.id
  )
  select r.*, count(*) over () from rows r
  where (coalesce(p_query, '') = '' or position(lower(left(p_query, 120)) in lower(r.name || ' ' || coalesce(r.owner_name, '') || ' ' || coalesce(r.owner_email, ''))) > 0)
    and (coalesce(p_allowed, '') = '' or (p_allowed = 'yes' and r.allowed) or (p_allowed = 'no' and not r.allowed))
  order by r.allowed desc, r.name, r.id
  limit least(greatest(p_limit, 1), 50) offset least(greatest(p_offset, 0), 10000);
end;
$$;
create function public.admin_payment_spaces(p_query text default '', p_allowed text default '', p_limit integer default 20, p_offset integer default 0)
returns table (id uuid, name text, city text, owner_name text, owner_email text, allowed boolean,
  configured boolean, enabled boolean, allowed_at timestamptz, total_count bigint)
language sql stable security invoker set search_path = '' as $$ select * from private.admin_payment_spaces(p_query, p_allowed, p_limit, p_offset) $$;

create function private.admin_set_payments_allowed(p_space uuid, p_allowed boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  if p_allowed is null or not exists (select 1 from public.establishments where id = p_space) then
    raise exception 'Espaço não encontrado.' using errcode = '22023';
  end if;
  insert into private.space_payment_settings (establishment_id) values (p_space) on conflict (establishment_id) do nothing;
  update private.space_payment_settings set allowed = p_allowed,
    allowed_at = case when p_allowed then now() end,
    allowed_by = case when p_allowed then auth.uid() end
  where establishment_id = p_space;
  if not p_allowed then
    -- Reservas aguardando pagamento desse espaço viram confirmadas normais.
    update public.calendar_entries
    set payment_status = null, payment_due_cents = null, payment_claimed_at = null
    where establishment_id = p_space and payment_status = 'pending';
  end if;
  perform private.audit(case when p_allowed then 'payment.allowed' else 'payment.disallowed' end, p_space, p_space);
end;
$$;
create function public.admin_set_payments_allowed(p_space uuid, p_allowed boolean) returns void
language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.admin_set_payments_allowed(p_space, p_allowed);
$$;

revoke all on function
  private.payments_allowed(uuid),
  private.space_payments_allowed(uuid), public.space_payments_allowed(uuid),
  private.admin_payment_spaces(text, text, integer, integer), public.admin_payment_spaces(text, text, integer, integer),
  private.admin_set_payments_allowed(uuid, boolean), public.admin_set_payments_allowed(uuid, boolean)
from public, anon, authenticated;
grant execute on function
  private.space_payments_allowed(uuid), public.space_payments_allowed(uuid),
  private.admin_payment_spaces(text, text, integer, integer), public.admin_payment_spaces(text, text, integer, integer),
  private.admin_set_payments_allowed(uuid, boolean), public.admin_set_payments_allowed(uuid, boolean)
to authenticated;


-- Migration: 20261130100000_payment_methods.sql
-- Formas de pagamento no local.
-- O dono marca as formas que o espaço aceita; o cliente escolhe uma ao agendar
-- e pode trocar depois. É só um aviso para o espaço: o app não cobra nada aqui.
-- Espaço sem formas configuradas: o cliente não vê escolha nenhuma.
-- (O PIX antecipado, liberado pela administração, continua separado.)

create function private.payment_methods_valid(p_methods text[]) returns boolean
language sql immutable set search_path = '' as $$
  select p_methods is not null and p_methods <@ array['cash', 'pix', 'credit', 'debit']::text[];
$$;

alter table public.establishments
  add column payment_methods text[] not null default '{}'
    check (private.payment_methods_valid(payment_methods));

alter table public.calendar_entries
  add column payment_method text check (payment_method in ('cash', 'pix', 'credit', 'debit'));

-- Dono salva as formas aceitas (pelo menos uma).
create function private.save_payment_methods(p_space uuid, p_methods text[]) returns void
language plpgsql security definer set search_path = '' as $$
declare v_methods text[];
begin
  if not private.is_space_owner(p_space) or not private.can_access(p_space, true) then
    raise exception 'Somente o dono do espaço altera as formas de pagamento.' using errcode = '42501';
  end if;
  select coalesce(array_agg(distinct m order by m), '{}') into v_methods from unnest(coalesce(p_methods, '{}')) m;
  if cardinality(v_methods) = 0 then
    raise exception 'Marque pelo menos uma forma de pagamento.' using errcode = '22023';
  end if;
  if not private.payment_methods_valid(v_methods) then
    raise exception 'Forma de pagamento inválida.' using errcode = '22023';
  end if;
  update public.establishments set payment_methods = v_methods where id = p_space;
  perform private.audit('payment.methods', p_space, p_space);
end;
$$;
create function public.save_payment_methods(p_space uuid, p_methods text[]) returns void
language sql security invoker set search_path = '' as $$ select private.save_payment_methods(p_space, p_methods) $$;

-- Cliente escolhe/troca a forma de pagamento de um agendamento seu, ainda por acontecer.
create function private.set_payment_method(p_id uuid, p_method text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_methods text[];
begin
  select e.payment_methods into v_methods
  from public.calendar_entries ce join public.establishments e on e.id = ce.establishment_id
  where ce.id = p_id and ce.customer_id = auth.uid() and ce.status = 'confirmed' and ce.starts_at > now()
  for update of ce;
  if not found then
    raise exception 'Agendamento não encontrado ou já realizado.' using errcode = '22023';
  end if;
  if cardinality(v_methods) = 0 then
    if p_method is not null then
      raise exception 'Este espaço ainda não informou as formas de pagamento.' using errcode = '22023';
    end if;
  elsif p_method is null or not (p_method = any(v_methods)) then
    raise exception 'Escolha uma das formas de pagamento aceitas pelo espaço.' using errcode = '22023';
  end if;
  update public.calendar_entries set payment_method = p_method where id = p_id;
end;
$$;
create function public.set_payment_method(p_id uuid, p_method text) returns void
language sql security invoker set search_path = '' as $$ select private.set_payment_method(p_id, p_method) $$;

-- Agendar já com a forma escolhida (na mesma transação).
drop function public.book_appointment(uuid, uuid, timestamptz, uuid, integer, integer);
create function private.book_with_method(p_professional uuid, p_service uuid, p_starts_at timestamptz, p_key uuid,
  p_expected_price integer, p_expected_duration integer, p_payment_method text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  v_id := private.book_checked(p_professional, p_service, p_starts_at, p_key, p_expected_price, p_expected_duration);
  perform private.set_payment_method(v_id, nullif(p_payment_method, ''));
  return v_id;
end;
$$;
create function public.book_appointment(p_professional uuid, p_service uuid, p_starts_at timestamptz, p_key uuid,
  p_expected_price integer, p_expected_duration integer, p_payment_method text default null)
returns uuid language sql security invoker set search_path = '' as $$
  select private.book_with_method(p_professional, p_service, p_starts_at, p_key, p_expected_price, p_expected_duration, p_payment_method);
$$;

-- Agenda com a forma de pagamento escolhida e as formas aceitas pelo espaço.
drop function public.list_appointments(text, uuid, date, date, text, integer, integer, uuid);
drop function private.list_appointments(text, uuid, date, date, text, integer, integer, uuid);
create function private.list_appointments(p_scope text, p_space uuid, p_from date, p_to date, p_status text, p_limit integer, p_offset integer, p_professional uuid)
returns table (id uuid, establishment_id uuid, space_name text, professional_id uuid, professional_name text, customer_name text, customer_phone text, service_id uuid, service_name text, price_cents integer, starts_at timestamptz, ends_at timestamptz, status text, kind text, timezone text,
  payment_status text, payment_due_cents integer, payment_claimed_at timestamptz, payment_method text, space_payment_methods text[], total_count bigint)
language plpgsql stable security definer set search_path = '' as $$
declare v_all boolean := true;
begin
  if auth.uid() is null or p_scope not in ('admin', 'space', 'customer', 'work') or (p_scope = 'admin' and not private.is_admin())
    or (p_scope = 'space' and not private.can_access(p_space)) then
    raise exception 'Agenda não autorizada.' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    raise exception 'Selecione um período de até 366 dias.' using errcode = '22023';
  end if;
  if p_scope = 'space' then v_all := private.is_space_owner(p_space); end if;
  return query
  select ce.id, ce.establishment_id, e.name, ce.professional_id, p.display_name, coalesce(pr.display_name, 'Cliente'), pr.phone,
    ce.service_id, ce.service_name_snapshot, ce.price_cents_snapshot, ce.starts_at, ce.ends_at, ce.status, ce.kind, e.timezone,
    ce.payment_status, ce.payment_due_cents, ce.payment_claimed_at, ce.payment_method, e.payment_methods, count(*) over ()
  from public.calendar_entries ce
  join public.establishments e on e.id = ce.establishment_id
  join public.professionals p on p.id = ce.professional_id
  left join public.profiles pr on pr.id = ce.customer_id
  where (p_scope = 'admin' or (p_scope = 'space' and ce.establishment_id = p_space) or (p_scope = 'customer' and ce.customer_id = auth.uid())
      or (p_scope = 'work' and private.is_my_professional(ce.professional_id)))
    and (v_all or private.is_my_professional(ce.professional_id))
    and (p_professional is null or ce.professional_id = p_professional)
    and (ce.starts_at at time zone e.timezone)::date between p_from and p_to
    and (coalesce(p_status, '') = '' or ce.status = p_status or (p_status = 'payment_pending' and ce.payment_status = 'pending' and ce.status = 'confirmed'))
  order by ce.starts_at desc, ce.id
  limit least(greatest(p_limit, 1), 50) offset least(greatest(p_offset, 0), 10000);
end;
$$;
create function public.list_appointments(p_scope text, p_space uuid, p_from date, p_to date, p_status text default '', p_limit integer default 20, p_offset integer default 0, p_professional uuid default null)
returns table (id uuid, establishment_id uuid, space_name text, professional_id uuid, professional_name text, customer_name text, customer_phone text, service_id uuid, service_name text, price_cents integer, starts_at timestamptz, ends_at timestamptz, status text, kind text, timezone text,
  payment_status text, payment_due_cents integer, payment_claimed_at timestamptz, payment_method text, space_payment_methods text[], total_count bigint)
language sql stable security invoker set search_path = '' as $$
  select * from private.list_appointments(p_scope, p_space, p_from, p_to, p_status, p_limit, p_offset, p_professional)
$$;

revoke all on function
  private.payment_methods_valid(text[]),
  private.save_payment_methods(uuid, text[]), public.save_payment_methods(uuid, text[]),
  private.set_payment_method(uuid, text), public.set_payment_method(uuid, text),
  private.book_with_method(uuid, uuid, timestamptz, uuid, integer, integer, text),
  public.book_appointment(uuid, uuid, timestamptz, uuid, integer, integer, text),
  private.list_appointments(text, uuid, date, date, text, integer, integer, uuid),
  public.list_appointments(text, uuid, date, date, text, integer, integer, uuid)
from public, anon, authenticated;
grant execute on function
  private.payment_methods_valid(text[]),
  private.save_payment_methods(uuid, text[]), public.save_payment_methods(uuid, text[]),
  private.set_payment_method(uuid, text), public.set_payment_method(uuid, text),
  private.book_with_method(uuid, uuid, timestamptz, uuid, integer, integer, text),
  public.book_appointment(uuid, uuid, timestamptz, uuid, integer, integer, text),
  private.list_appointments(text, uuid, date, date, text, integer, integer, uuid),
  public.list_appointments(text, uuid, date, date, text, integer, integer, uuid)
to authenticated;


-- Migration: 20261130120536_enforce_admin_mfa.sql
-- A identidade administrativa permite apenas descobrir o próprio papel para cadastrar MFA.
-- A autorização de qualquer operação administrativa continua centralizada em is_admin().
create function private.is_platform_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null
    and exists (select 1 from private.platform_admins where user_id = auth.uid());
$$;
revoke all on function private.is_platform_admin() from public, anon, authenticated;
grant execute on function private.is_platform_admin() to authenticated;

create or replace function private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_platform_admin()
    and coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
    and exists (select 1 from auth.mfa_factors where user_id = auth.uid() and status = 'verified');
$$;

-- is_admin nesta resposta descreve o vínculo, não concede permissões sobre outros dados.
-- Sem isto, o novo administrador não conseguiria chegar à tela de ativação de MFA.
create or replace function public.my_access()
returns table(is_admin boolean, establishment_id uuid, permission text)
language sql stable security invoker set search_path = '' as $$
  select private.is_platform_admin(), m.establishment_id, m.permission
  from (select 1) x
  left join public.establishment_members m on m.user_id = auth.uid()
  where auth.uid() is not null;
$$;


-- Migration: 20261205220000_jpeg_images_for_iphone.sql
-- Fotos enviadas pelo iPhone/iPad.
-- Os navegadores do iPhone (Safari e todos os outros, que usam o motor do Safari) não gravam
-- imagens em WebP: o app converte para JPEG nesses aparelhos. Foto de perfil e foto do
-- profissional passam a aceitar .jpg, além de .webp. Capa e logo do espaço já aceitavam.

-- Foto de perfil da conta.
update storage.buckets set allowed_mime_types = array['image/webp', 'image/jpeg'] where id = 'avatars';

drop policy avatars_insert on storage.objects;
create policy avatars_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'avatars'
  and name ~ '^[0-9a-f-]{36}/avatar-[0-9a-f-]{36}\.(webp|jpg)$'
  and split_part(name, '/', 1) = auth.uid()::text
);

alter table public.profiles drop constraint profiles_avatar_path_check;
alter table public.profiles add constraint profiles_avatar_path_check check (
  avatar_path is null or (avatar_path ~ '^[0-9a-f-]{36}/avatar-[0-9a-f-]{36}\.(webp|jpg)$' and split_part(avatar_path, '/', 1) = id::text)
);

create or replace function private.set_my_avatar(p_path text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_old text;
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode = '42501'; end if;
  if p_path is not null then
    if p_path !~ ('^' || auth.uid()::text || '/avatar-[0-9a-f-]{36}\.(webp|jpg)$') then
      raise exception 'Arquivo inválido.' using errcode = '22023';
    end if;
    if not exists (select 1 from storage.objects where bucket_id = 'avatars' and name = p_path) then
      raise exception 'Envie a imagem antes de salvá-la.' using errcode = '22023';
    end if;
  end if;
  select avatar_path into v_old from public.profiles where id = auth.uid() for update;
  update public.profiles set avatar_path = p_path where id = auth.uid();
  return case when v_old is distinct from p_path then v_old end;
end;
$$;

-- Foto do profissional (bucket space-images, que já aceita JPEG).
alter table public.professionals drop constraint professionals_photo_path_check;
alter table public.professionals add constraint professionals_photo_path_check check (
  photo_path is null or (
    photo_path ~ '^[0-9a-f-]{36}/professional-[0-9a-f-]{36}\.(webp|jpg)$'
    and split_part(photo_path, '/', 1) = establishment_id::text
  )
);

drop policy space_images_insert on storage.objects;
create policy space_images_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'space-images'
  and (
    name ~ '^[0-9a-f-]{36}/(cover|logo)-[0-9a-f-]{36}\.(webp|jpg|png)$'
    or name ~ '^[0-9a-f-]{36}/professional-[0-9a-f-]{36}\.(webp|jpg)$'
  )
  and private.can_access((storage.foldername(name))[1]::uuid, true)
);

create or replace function private.set_professional_photo(p_professional uuid, p_path text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_space uuid; v_old text;
begin
  select establishment_id, photo_path into v_space, v_old from public.professionals where id = p_professional for update;
  if v_space is null then raise exception 'Profissional não encontrado.' using errcode = '22023'; end if;
  if not private.can_access(v_space, true) then raise exception 'Sem permissão para alterar este profissional.' using errcode = '42501'; end if;
  if p_path is not null then
    if p_path !~ ('^' || v_space::text || '/professional-[0-9a-f-]{36}\.(webp|jpg)$') then
      raise exception 'Arquivo não pertence a este espaço.' using errcode = '22023';
    end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'space-images' and o.name = p_path) then
      raise exception 'Envie a imagem antes de salvá-la.' using errcode = '22023';
    end if;
  end if;
  update public.professionals set photo_path = p_path where id = p_professional;
  perform private.audit('professional.photo', p_professional, v_space);
  return case when v_old is distinct from p_path then v_old end;
end;
$$;


-- Migration: 20261205230000_space_trash_category_style.sql
-- 1) Lixeira de espaços: o Super Admin exclui um espaço (vai para a lixeira, some de tudo e pode
--    ser restaurado) e pode esvaziar a lixeira (apaga de vez, com tudo o que é do espaço).
-- 2) Ícone e cor de cada categoria, escolhidos pelo Super Admin.

-- ========== 1. Lixeira de espaços ==========
alter table public.establishments
  add column deleted_at timestamptz,
  add column deleted_by uuid references auth.users(id) on delete set null;
create index establishments_deleted_idx on public.establishments(deleted_at) where deleted_at is not null;

-- Espaço na lixeira: fora do catálogo, sem horários, sem reservas (mesma regra do bloqueio por assinatura).
create or replace function private.space_billing_ok(p_space uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select not exists (select 1 from public.establishments where id = p_space and deleted_at is not null)
    and coalesce((select not blocked from private.billing_state(p_space) limit 1), true);
$$;

-- Equipe de espaço na lixeira perde o acesso ao painel dele (a administração continua vendo).
create or replace function private.can_access(p_space uuid, p_write boolean default false) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare v_member boolean;
begin
  if auth.uid() is null then return false; end if;
  if private.is_admin() then return true; end if;
  if not private.mfa_ok() then return false; end if;
  if exists (select 1 from public.establishments where id = p_space and deleted_at is not null) then return false; end if;
  v_member := exists (
    select 1 from public.establishment_members
    where establishment_id = p_space and user_id = auth.uid()
      and (not p_write or permission = 'owner')
  );
  if v_member and p_write and not private.space_billing_ok(p_space) then
    raise exception 'O período de uso deste espaço terminou. Regularize a assinatura em Assinatura para voltar a editar.'
      using errcode = '42501';
  end if;
  return v_member;
end;
$$;

-- Espaço ativo (fora da lixeira).
create function private.space_active(p_space uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.establishments where id = p_space and deleted_at is null);
$$;

-- Vínculos da conta sem os espaços que estão na lixeira.
create or replace function public.my_access()
returns table(is_admin boolean, establishment_id uuid, permission text)
language sql stable security invoker set search_path = '' as $$
  select private.is_platform_admin(), m.establishment_id, m.permission
  from (select 1) x
  left join public.establishment_members m on m.user_id = auth.uid()
    and private.space_active(m.establishment_id)
  where auth.uid() is not null;
$$;

create or replace function private.my_work()
returns table(establishment_id uuid, establishment_name text, permission text, professional_id uuid, professional_name text, professional_photo text)
language sql stable security definer set search_path = '' as $$
  select m.establishment_id, e.name, m.permission, pa.professional_id, p.display_name, p.photo_path
  from public.establishment_members m
  join public.establishments e on e.id = m.establishment_id and e.deleted_at is null
  left join private.professional_accounts pa on pa.establishment_id = m.establishment_id and pa.user_id = m.user_id
  left join public.professionals p on p.id = pa.professional_id
  where m.user_id = auth.uid()
  order by e.name;
$$;

-- Indicadores e listas da administração ignoram a lixeira.
CREATE OR REPLACE FUNCTION private.dashboard_metrics(p_space uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_result jsonb; v_own boolean;
begin
  if (p_space is null and not private.is_admin()) or (p_space is not null and not private.can_access(p_space)) then
    raise exception 'Painel não autorizado.' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    raise exception 'Período inválido.' using errcode = '22023';
  end if;
  v_own := p_space is not null and not private.is_space_owner(p_space);
  with period as (
    select ce.* from public.calendar_entries ce join public.establishments e on e.id = ce.establishment_id
    where (p_space is null or ce.establishment_id = p_space) and ce.kind = 'appointment'
      and (not v_own or private.is_my_professional(ce.professional_id))
      and (ce.starts_at at time zone e.timezone)::date between p_from and p_to
  )
  select jsonb_build_object(
    'own', v_own,
    'spaces', (select count(*) from public.establishments where deleted_at is null and (p_space is null or id = p_space)),
    'pending_spaces', (select count(*) from public.establishments where deleted_at is null and review_status = 'pending' and (p_space is null or id = p_space)),
    'customers', case when p_space is null then (select count(*) from public.profiles) else (select count(distinct customer_id) from period) end,
    'services', (select count(*) from public.services where active and (p_space is null or establishment_id = p_space)),
    'professionals', (select count(*) from public.professionals where active and (p_space is null or establishment_id = p_space)),
    'appointments', count(*), 'confirmed', count(*) filter (where status = 'confirmed'),
    'completed', count(*) filter (where status = 'completed'), 'cancelled', count(*) filter (where status = 'cancelled'),
    'booked_cents', coalesce(sum(price_cents_snapshot) filter (where status in ('confirmed', 'completed')), 0),
    'completed_cents', coalesce(sum(price_cents_snapshot) filter (where status = 'completed'), 0),
    'daily', (select coalesce(jsonb_agg(jsonb_build_object('date', d.day::date, 'count',
        (select count(*) from period pp join public.establishments ee on ee.id = pp.establishment_id
         where (pp.starts_at at time zone ee.timezone)::date = d.day::date)) order by d.day), '[]'::jsonb)
      from generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') d(day))
  ) into v_result from period;
  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION private.admin_billing_list(p_query text, p_status text, p_limit integer, p_offset integer)
 RETURNS TABLE(id uuid, name text, city text, owner_name text, owner_email text, review_status text, status text, plan_status text, trial_ends_at timestamp with time zone, paid_until timestamp with time zone, ends_at timestamp with time zone, days_left integer, blocked boolean, last_payment_at timestamp with time zone, admin_note text, created_at timestamp with time zone, total_count bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  return query
  with rows as (
    select e.id, e.name, e.city,
      (select p.display_name from public.establishment_members m join public.profiles p on p.id = m.user_id
        where m.establishment_id = e.id and m.permission = 'owner' order by m.created_at limit 1) as owner_name,
      (select u.email::text from public.establishment_members m join auth.users u on u.id = m.user_id
        where m.establishment_id = e.id and m.permission = 'owner' order by m.created_at limit 1) as owner_email,
      e.review_status, st.status, st.plan_status, sb.trial_ends_at, sb.paid_until, st.ends_at, st.days_left, st.blocked,
      sb.last_payment_at, coalesce(sb.admin_note, '') as admin_note, e.created_at
    from public.establishments e
    cross join lateral private.billing_state(e.id) st
    left join private.space_billing sb on sb.establishment_id = e.id
    where e.deleted_at is null
  )
  select r.*, count(*) over () from rows r
  where (coalesce(p_query, '') = '' or position(lower(left(p_query, 120)) in lower(r.name || ' ' || coalesce(r.owner_name, '') || ' ' || coalesce(r.owner_email, ''))) > 0)
    and (coalesce(p_status, '') = ''
      or (p_status = 'trial' and r.status in ('trial', 'trial_ending'))
      or (p_status = 'attention' and r.status in ('trial_ending', 'due_soon', 'overdue'))
      or (p_status = 'blocked' and r.blocked)
      or (p_status = 'active' and r.status in ('active', 'due_soon', 'overdue'))
      or (p_status = 'suspended' and r.status = 'suspended'))
  order by r.blocked desc, r.ends_at asc nulls last, r.name, r.id
  limit least(greatest(p_limit, 1), 50) offset least(greatest(p_offset, 0), 10000);
end;
$function$;

CREATE OR REPLACE FUNCTION private.admin_payment_spaces(p_query text, p_allowed text, p_limit integer, p_offset integer)
 RETURNS TABLE(id uuid, name text, city text, owner_name text, owner_email text, allowed boolean, configured boolean, enabled boolean, allowed_at timestamp with time zone, total_count bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  return query
  with rows as (
    select e.id, e.name, e.city,
      (select p.display_name from public.establishment_members m join public.profiles p on p.id = m.user_id
        where m.establishment_id = e.id and m.permission = 'owner' order by m.created_at limit 1) as owner_name,
      (select u.email::text from public.establishment_members m join auth.users u on u.id = m.user_id
        where m.establishment_id = e.id and m.permission = 'owner' order by m.created_at limit 1) as owner_email,
      coalesce(s.allowed, false) as allowed, coalesce(s.pix_key, '') <> '' as configured,
      coalesce(s.enabled, false) as enabled, s.allowed_at
    from public.establishments e
    left join private.space_payment_settings s on s.establishment_id = e.id
    where e.deleted_at is null
  )
  select r.*, count(*) over () from rows r
  where (coalesce(p_query, '') = '' or position(lower(left(p_query, 120)) in lower(r.name || ' ' || coalesce(r.owner_name, '') || ' ' || coalesce(r.owner_email, ''))) > 0)
    and (coalesce(p_allowed, '') = '' or (p_allowed = 'yes' and r.allowed) or (p_allowed = 'no' and not r.allowed))
  order by r.allowed desc, r.name, r.id
  limit least(greatest(p_limit, 1), 50) offset least(greatest(p_offset, 0), 10000);
end;
$function$;

-- Mover para a lixeira: cancela os agendamentos futuros (os clientes recebem o aviso de cancelamento).
create function private.admin_trash_space(p_space uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  update public.establishments set deleted_at = now(), deleted_by = auth.uid()
  where id = p_space and deleted_at is null;
  if not found then raise exception 'Espaço não encontrado ou já está na lixeira.' using errcode = '22023'; end if;
  update public.calendar_entries
  set status = 'cancelled', cancellation_reason = 'O espaço não está mais disponível na Zelupia.'
  where establishment_id = p_space and status = 'confirmed' and kind = 'appointment' and starts_at > now();
  perform private.audit('space.trashed', p_space, p_space);
end;
$$;

-- Restaurar: volta como estava (os agendamentos cancelados continuam cancelados).
create function private.admin_restore_space(p_space uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  update public.establishments set deleted_at = null, deleted_by = null where id = p_space and deleted_at is not null;
  if not found then raise exception 'Este espaço não está na lixeira.' using errcode = '22023'; end if;
  perform private.audit('space.restored', p_space, p_space);
end;
$$;

-- Apaga de vez um espaço da lixeira e tudo o que é dele. Devolve as fotos para o app apagar do armazenamento.
create function private.purge_space(p_space uuid) returns text[]
language plpgsql security definer set search_path = '' as $$
declare v_files text[];
begin
  select array_remove(array[e.cover_path, e.logo_path], null) ||
    coalesce((select array_agg(p.photo_path) from public.professionals p where p.establishment_id = e.id and p.photo_path is not null), '{}')
  into v_files
  from public.establishments e where e.id = p_space and e.deleted_at is not null;
  if v_files is null then raise exception 'Só é possível apagar de vez um espaço que está na lixeira.' using errcode = '22023'; end if;
  delete from private.reschedule_requests r using public.calendar_entries ce
    where r.appointment_id = ce.id and ce.establishment_id = p_space;
  delete from public.calendar_entries where establishment_id = p_space;
  delete from public.weekly_availability where establishment_id = p_space;
  delete from public.professional_services where establishment_id = p_space;
  delete from public.professionals where establishment_id = p_space;
  delete from public.services where establishment_id = p_space;
  delete from public.establishment_members where establishment_id = p_space;
  delete from private.space_marketing_consent where establishment_id = p_space;
  update private.legal_acceptances set establishment_id = null where establishment_id = p_space;
  update private.audit_log set establishment_id = null where establishment_id = p_space;
  delete from public.establishments where id = p_space;
  return v_files;
end;
$$;

create function private.admin_purge_space(p_space uuid) returns text[]
language plpgsql security definer set search_path = '' as $$
declare v_files text[];
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  v_files := private.purge_space(p_space);
  perform private.audit('space.purged', p_space, null);
  return v_files;
end;
$$;

-- Esvaziar a lixeira: apaga de vez todos os espaços que estão nela.
create function private.admin_empty_trash() returns text[]
language plpgsql security definer set search_path = '' as $$
declare v_space uuid; v_files text[] := '{}';
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  for v_space in select id from public.establishments where deleted_at is not null loop
    v_files := v_files || private.purge_space(v_space);
    perform private.audit('space.purged', v_space, null);
  end loop;
  return v_files;
end;
$$;

-- Ações sensíveis: pedem a senha confirmada nos últimos 10 minutos.
create function public.admin_trash_space(p_space uuid) returns void
language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.admin_trash_space(p_space);
$$;
create function public.admin_restore_space(p_space uuid) returns void
language sql security invoker set search_path = '' as $$ select private.admin_restore_space(p_space) $$;
create function public.admin_purge_space(p_space uuid) returns text[]
language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.admin_purge_space(p_space);
$$;
create function public.admin_empty_trash() returns text[]
language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.admin_empty_trash();
$$;

revoke all on function private.admin_trash_space(uuid), private.admin_restore_space(uuid), private.purge_space(uuid),
  private.admin_purge_space(uuid), private.admin_empty_trash(), private.space_active(uuid),
  public.admin_trash_space(uuid), public.admin_restore_space(uuid), public.admin_purge_space(uuid), public.admin_empty_trash()
from public, anon, authenticated;
grant execute on function private.admin_trash_space(uuid), private.admin_restore_space(uuid),
  private.admin_purge_space(uuid), private.admin_empty_trash(), private.space_active(uuid),
  public.admin_trash_space(uuid), public.admin_restore_space(uuid), public.admin_purge_space(uuid), public.admin_empty_trash()
to authenticated;

-- ========== 2. Ícone e cor das categorias ==========
alter table public.categories
  add column icon text not null default 'sparkles' check (icon ~ '^[a-z0-9-]{1,40}$'),
  add column color text not null default '#F0E9FC' check (color ~ '^#[0-9A-Fa-f]{6}$');
-- As categorias de hoje continuam com o ícone e a cor que já tinham.
update public.categories set icon = 'scissors', color = '#F0E9FC' where id = 'barbearia';
update public.categories set icon = 'sparkles', color = '#F9EAF2' where id = 'cabelo';
update public.categories set icon = 'paintbrush', color = '#E8F6F1' where id = 'unhas';
update public.categories set icon = 'eye', color = '#FFF3E4' where id = 'sobrancelhas';

drop function public.save_category(text, text, text, integer, boolean);
drop function private.save_category(text, text, text, integer, boolean);
create function private.save_category(p_id text, p_name text, p_description text, p_order integer, p_active boolean,
  p_icon text, p_color text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'Somente a Zelupia pode gerenciar categorias.' using errcode = '42501'; end if;
  if char_length(p_description) > 250 or p_order not between 0 and 1000 then
    raise exception 'Descrição ou ordenação inválida.' using errcode = '22023';
  end if;
  if coalesce(p_icon, '') !~ '^[a-z0-9-]{1,40}$' then raise exception 'Ícone inválido.' using errcode = '22023'; end if;
  if coalesce(p_color, '') !~ '^#[0-9A-Fa-f]{6}$' then raise exception 'Cor inválida. Use o formato #RRGGBB.' using errcode = '22023'; end if;
  insert into public.categories(id, name, description, display_order, active, icon, color)
  values (p_id, btrim(p_name), p_description, p_order, p_active, p_icon, upper(p_color))
  on conflict (id) do update set name = excluded.name, description = excluded.description,
    display_order = excluded.display_order, active = excluded.active, icon = excluded.icon, color = excluded.color;
  perform private.audit('category.saved', null, null);
end;
$$;
create function public.save_category(p_id text, p_name text, p_description text, p_order integer, p_active boolean,
  p_icon text default 'sparkles', p_color text default '#F0E9FC') returns void
language sql security invoker set search_path = '' as $$
  select private.save_category(p_id, p_name, p_description, p_order, p_active, p_icon, p_color)
$$;
revoke all on function private.save_category(text, text, text, integer, boolean, text, text),
  public.save_category(text, text, text, integer, boolean, text, text) from public, anon, authenticated;
grant execute on function private.save_category(text, text, text, integer, boolean, text, text),
  public.save_category(text, text, text, integer, boolean, text, text) to authenticated;


-- Migration: 20261206000000_friendly_space_links.sql
-- Link amigável do espaço: /espacos/<nome-do-espaco> no lugar de /espacos/espaco-<uuid>.
--   * gerado a partir do nome (sem acento, minúsculas, hífen); se repetir, entra a cidade e depois um número;
--   * não muda sozinho quando o nome do espaço muda (não quebra links divulgados);
--   * o dono pode editar o link em "Meu espaço";
--   * links antigos continuam funcionando: o app consulta resolve_space_slug e redireciona.

create function private.slugify(p_text text) returns text
language sql immutable set search_path = '' as $$
  select left(trim(both '-' from regexp_replace(
    lower(translate(coalesce(p_text, ''),
      'áàâãäåÁÀÂÃÄÅéèêëÉÈÊËíìîïÍÌÎÏóòôõöÓÒÔÕÖúùûüÚÙÛÜçÇñÑ',
      'aaaaaaaaaaaaeeeeeeeeiiiiiiiioooooooooouuuuuuuuccnn')),
    '[^a-z0-9]+', '-', 'g')), 60);
$$;

-- Primeiro link livre: nome, nome-cidade, nome-cidade-2, ...
create function private.unique_space_slug(p_name text, p_city text, p_space uuid) returns text
language plpgsql stable security definer set search_path = '' as $$
declare
  v_base text := trim(both '-' from left(private.slugify(p_name), 50));
  v_try text;
  n integer := 1;
begin
  if char_length(v_base) < 3 then v_base := trim(both '-' from 'espaco-' || v_base); end if;
  v_try := v_base;
  if not private.space_slug_taken(v_try, p_space) then return v_try; end if;
  v_base := trim(both '-' from left(v_base || '-' || private.slugify(p_city), 56));
  v_try := v_base;
  while private.space_slug_taken(v_try, p_space) loop
    n := n + 1;
    v_try := v_base || '-' || n;
  end loop;
  return v_try;
end;
$$;

-- Links antigos de cada espaço (para redirecionar quem abrir um link já compartilhado).
create table private.space_slug_history (
  slug text primary key,
  establishment_id uuid not null references public.establishments(id) on delete cascade,
  replaced_at timestamptz not null default now()
);
alter table private.space_slug_history enable row level security;
revoke all on private.space_slug_history from public, anon, authenticated;

create function private.space_slug_taken(p_slug text, p_space uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.establishments where slug = p_slug and id is distinct from p_space)
    or exists (select 1 from private.space_slug_history where slug = p_slug and establishment_id is distinct from p_space);
$$;

-- Espaço novo (que nasce com o link técnico espaco-<uuid>) já ganha o link amigável.
create function private.friendly_slug_on_insert() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.slug is null or new.slug ~ '^espaco-[0-9a-f-]{36}$' then
    new.slug := private.unique_space_slug(new.name, new.city, new.id);
  end if;
  return new;
end;
$$;
create trigger establishments_friendly_slug before insert on public.establishments
for each row execute function private.friendly_slug_on_insert();

-- Guarda o link anterior sempre que o link muda.
create function private.remember_old_slug() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.slug is distinct from old.slug then
    insert into private.space_slug_history (slug, establishment_id) values (old.slug, old.id)
    on conflict (slug) do update set establishment_id = excluded.establishment_id, replaced_at = now();
    delete from private.space_slug_history where slug = new.slug;
  end if;
  return null;
end;
$$;
create trigger establishments_remember_slug after update of slug on public.establishments
for each row execute function private.remember_old_slug();

-- Espaços que já existem com o link técnico ganham o link amigável (o antigo continua funcionando).
do $$
declare r record;
begin
  for r in select id, name, city from public.establishments where slug ~ '^espaco-[0-9a-f-]{36}$' order by created_at, id loop
    update public.establishments set slug = private.unique_space_slug(r.name, r.city, r.id) where id = r.id;
  end loop;
end;
$$;

-- Link antigo -> link atual (para o app redirecionar). Nulo se não existir.
create function private.resolve_space_slug(p_slug text) returns text
language sql stable security definer set search_path = '' as $$
  select e.slug from private.space_slug_history h
  join public.establishments e on e.id = h.establishment_id and e.deleted_at is null
  where h.slug = left(p_slug, 120)
  limit 1;
$$;
create function public.resolve_space_slug(p_slug text) returns text
language sql stable security invoker set search_path = '' as $$ select private.resolve_space_slug(p_slug) $$;

-- Dono edita o link do espaço.
create function private.set_space_slug(p_space uuid, p_slug text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_slug text := lower(btrim(coalesce(p_slug, '')));
begin
  if not private.can_access(p_space, true) then
    raise exception 'Somente o dono do espaço altera o link.' using errcode = '42501';
  end if;
  if v_slug !~ '^[a-z0-9]+(-[a-z0-9]+)*$' or char_length(v_slug) not between 3 and 60 then
    raise exception 'Use de 3 a 60 caracteres: letras minúsculas sem acento, números e hífen (ex.: studio-bella).'
      using errcode = '22023';
  end if;
  if private.space_slug_taken(v_slug, p_space) then
    raise exception 'Esse link já está em uso por outro espaço. Escolha outro.' using errcode = '22023';
  end if;
  update public.establishments set slug = v_slug where id = p_space and slug is distinct from v_slug;
  perform private.audit('space.link', p_space, p_space);
  return v_slug;
end;
$$;
create function public.set_space_slug(p_space uuid, p_slug text) returns text
language sql security invoker set search_path = '' as $$ select private.set_space_slug(p_space, p_slug) $$;

revoke all on function private.slugify(text), private.unique_space_slug(text, text, uuid), private.space_slug_taken(text, uuid),
  private.friendly_slug_on_insert(), private.remember_old_slug(), private.resolve_space_slug(text), public.resolve_space_slug(text),
  private.set_space_slug(uuid, text), public.set_space_slug(uuid, text)
from public, anon, authenticated;
grant execute on function private.resolve_space_slug(text), public.resolve_space_slug(text) to anon, authenticated;
grant execute on function private.set_space_slug(uuid, text), public.set_space_slug(uuid, text) to authenticated;


-- Migration: 20261206010000_hide_trashed_spaces.sql
-- Espaço na lixeira some do catálogo para todo mundo.
-- O catálogo usa as regras de leitura da tabela; para quem está logado como Super Admin
-- (ou faz parte da equipe do espaço) essas regras liberam o espaço. Agora a busca e a
-- lista de cidades ignoram explicitamente os espaços da lixeira.

CREATE OR REPLACE FUNCTION public.search_catalog(p_city text, p_query text DEFAULT ''::text, p_category text DEFAULT ''::text, p_sort text DEFAULT 'name'::text, p_limit integer DEFAULT 12, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, slug text, name text, category_id text, city text, neighborhood text, description text, image_path text, cover_path text, logo_path text, is_demo boolean, price_cents integer, total_count bigint)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with matching as (
    select e.id, e.slug, e.name, e.category_id, e.city, e.neighborhood, e.description, e.image_path, e.cover_path, e.logo_path, e.is_demo,
      (select min(s.price_cents) from public.services s where s.establishment_id = e.id and s.active) as price_cents
    from public.establishments e
    where e.published and e.deleted_at is null and e.city = p_city
      and (coalesce(p_category, '') = '' or e.category_id = p_category or exists (select 1 from public.services s where s.establishment_id = e.id and s.category_id = p_category and s.active))
      and (btrim(coalesce(p_query, '')) = '' or position(extensions.unaccent(lower(btrim(left(p_query, 160)))) in extensions.unaccent(lower(e.name || ' ' || e.description || ' ' || e.neighborhood))) > 0
        or exists (select 1 from public.services s join public.categories c on c.id = s.category_id where s.establishment_id = e.id and s.active and position(extensions.unaccent(lower(btrim(left(p_query, 160)))) in extensions.unaccent(lower(s.name || ' ' || s.description || ' ' || c.name))) > 0))
  )
  select matching.*, count(*) over () as total_count from matching
  order by case when p_sort = 'price' then matching.price_cents end asc nulls last, matching.name, matching.id
  limit least(greatest(coalesce(p_limit, 12), 1), 24) offset least(greatest(coalesce(p_offset, 0), 0), 10000);
$function$;

CREATE OR REPLACE FUNCTION public.catalog_cities()
 RETURNS TABLE(city text, state_code text)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select distinct e.city,e.state_code from public.establishments e where e.published and e.deleted_at is null and e.review_status='approved' order by e.city,e.state_code limit 100;
$function$;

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
