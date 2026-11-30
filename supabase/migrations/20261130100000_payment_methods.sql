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
