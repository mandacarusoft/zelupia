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
