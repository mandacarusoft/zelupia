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
