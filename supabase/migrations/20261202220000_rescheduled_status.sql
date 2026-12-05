-- Marca de remarcação: o agendamento continua "Confirmado", mas guarda quando e por quem foi
-- remarcado, para aparecer a etiqueta "Remarcado" na agenda do espaço e na do cliente.
alter table public.calendar_entries
  add column rescheduled_at timestamptz,
  add column rescheduled_by text check (rescheduled_by in ('customer', 'space')),
  add column original_starts_at timestamptz;

create function private.mark_rescheduled() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.kind = 'appointment' and new.starts_at is distinct from old.starts_at then
    new.rescheduled_at := now();
    new.rescheduled_by := case when auth.uid() is not null and auth.uid() = new.customer_id then 'customer' else 'space' end;
    -- Guarda o primeiro horário marcado (remarcações seguidas mantêm o original).
    new.original_starts_at := coalesce(old.original_starts_at, old.starts_at);
  end if;
  return new;
end;
$$;
create trigger calendar_entries_mark_rescheduled
before update of starts_at on public.calendar_entries
for each row execute function private.mark_rescheduled();
revoke all on function private.mark_rescheduled() from public, anon, authenticated;

-- Agenda com a marca de remarcação (e filtro "rescheduled").
drop function public.list_appointments(text, uuid, date, date, text, integer, integer, uuid);
drop function private.list_appointments(text, uuid, date, date, text, integer, integer, uuid);
create function private.list_appointments(p_scope text, p_space uuid, p_from date, p_to date, p_status text, p_limit integer, p_offset integer, p_professional uuid)
returns table (id uuid, establishment_id uuid, space_name text, professional_id uuid, professional_name text, customer_name text, customer_phone text, service_id uuid, service_name text, price_cents integer, starts_at timestamptz, ends_at timestamptz, status text, kind text, timezone text,
  payment_status text, payment_due_cents integer, payment_claimed_at timestamptz, payment_method text, space_payment_methods text[],
  rescheduled_at timestamptz, rescheduled_by text, original_starts_at timestamptz, total_count bigint)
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
    ce.payment_status, ce.payment_due_cents, ce.payment_claimed_at, ce.payment_method, e.payment_methods,
    ce.rescheduled_at, ce.rescheduled_by, ce.original_starts_at, count(*) over ()
  from public.calendar_entries ce
  join public.establishments e on e.id = ce.establishment_id
  join public.professionals p on p.id = ce.professional_id
  left join public.profiles pr on pr.id = ce.customer_id
  where (p_scope = 'admin' or (p_scope = 'space' and ce.establishment_id = p_space) or (p_scope = 'customer' and ce.customer_id = auth.uid())
      or (p_scope = 'work' and private.is_my_professional(ce.professional_id)))
    and (v_all or private.is_my_professional(ce.professional_id))
    and (p_professional is null or ce.professional_id = p_professional)
    and (ce.starts_at at time zone e.timezone)::date between p_from and p_to
    and (coalesce(p_status, '') = '' or ce.status = p_status
      or (p_status = 'payment_pending' and ce.payment_status = 'pending' and ce.status = 'confirmed')
      or (p_status = 'rescheduled' and ce.rescheduled_at is not null and ce.status = 'confirmed'))
  order by ce.starts_at desc, ce.id
  limit least(greatest(p_limit, 1), 50) offset least(greatest(p_offset, 0), 10000);
end;
$$;
create function public.list_appointments(p_scope text, p_space uuid, p_from date, p_to date, p_status text default '', p_limit integer default 20, p_offset integer default 0, p_professional uuid default null)
returns table (id uuid, establishment_id uuid, space_name text, professional_id uuid, professional_name text, customer_name text, customer_phone text, service_id uuid, service_name text, price_cents integer, starts_at timestamptz, ends_at timestamptz, status text, kind text, timezone text,
  payment_status text, payment_due_cents integer, payment_claimed_at timestamptz, payment_method text, space_payment_methods text[],
  rescheduled_at timestamptz, rescheduled_by text, original_starts_at timestamptz, total_count bigint)
language sql stable security invoker set search_path = '' as $$
  select * from private.list_appointments(p_scope, p_space, p_from, p_to, p_status, p_limit, p_offset, p_professional)
$$;

revoke all on function
  private.list_appointments(text, uuid, date, date, text, integer, integer, uuid),
  public.list_appointments(text, uuid, date, date, text, integer, integer, uuid)
from public, anon, authenticated;
grant execute on function
  private.list_appointments(text, uuid, date, date, text, integer, integer, uuid),
  public.list_appointments(text, uuid, date, date, text, integer, integer, uuid)
to authenticated;
