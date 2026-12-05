-- Avisos de cancelamento e remarcação.
--   Espaço (dono/administração) cancela ou remarca  -> aviso para o cliente.
--   Cliente cancela ou remarca                       -> aviso para o dono e para o profissional do horário.
-- Os avisos ficam no banco: aparecem em qualquer aparelho até a pessoa marcar como visto.
-- Gerados por trigger em calendar_entries, então valem para qualquer caminho (app, API, scripts).

create table private.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  audience text not null check (audience in ('customer', 'team')),
  kind text not null check (kind in ('cancelled', 'rescheduled')),
  establishment_id uuid references public.establishments(id) on delete cascade,
  appointment_id uuid references public.calendar_entries(id) on delete cascade,
  data jsonb not null default '{}',
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index notifications_user_idx on private.notifications(user_id, audience, read_at, created_at desc);
alter table private.notifications enable row level security;
revoke all on private.notifications from public, anon, authenticated;

create function private.notify_appointment_change() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_kind text;
  v_actor uuid := auth.uid();
  v_data jsonb;
begin
  if new.kind <> 'appointment' or new.customer_id is null then return null; end if;
  if old.status = 'confirmed' and new.status = 'cancelled' then
    v_kind := 'cancelled';
  elsif new.status = 'confirmed' and new.starts_at is distinct from old.starts_at then
    v_kind := 'rescheduled';
  else
    return null;
  end if;

  select jsonb_build_object(
    'service_name', new.service_name_snapshot,
    'space_name', e.name,
    'space_slug', e.slug,
    'timezone', e.timezone,
    'starts_at', new.starts_at,
    'old_starts_at', old.starts_at,
    'reason', case when v_kind = 'cancelled' then nullif(btrim(coalesce(new.cancellation_reason, '')), '') end,
    'professional_name', p.display_name,
    'customer_name', coalesce(pr.display_name, 'Cliente'),
    'customer_phone', pr.phone)
  into v_data
  from public.establishments e
  join public.professionals p on p.id = new.professional_id
  left join public.profiles pr on pr.id = new.customer_id
  where e.id = new.establishment_id;

  if v_actor is not null and v_actor = new.customer_id then
    -- Cliente mudou: avisa os donos do espaço e quem atende (sem repetir a mesma pessoa).
    insert into private.notifications (user_id, audience, kind, establishment_id, appointment_id, data)
    select distinct r.user_id, 'team', v_kind, new.establishment_id, new.id, v_data
    from (
      select m.user_id from public.establishment_members m
      where m.establishment_id = new.establishment_id and m.permission = 'owner'
      union
      select pa.user_id from private.professional_accounts pa where pa.professional_id = new.professional_id
    ) r
    where r.user_id <> new.customer_id;
  else
    -- Espaço (ou administração) mudou: avisa o cliente.
    insert into private.notifications (user_id, audience, kind, establishment_id, appointment_id, data)
    values (new.customer_id, 'customer', v_kind, new.establishment_id, new.id, v_data);
  end if;
  return null;
end;
$$;
create trigger calendar_entries_notify
after update of status, starts_at on public.calendar_entries
for each row execute function private.notify_appointment_change();

-- Avisos da pessoa logada (últimos 30 dias), não vistos primeiro.
create function private.my_notifications(p_audience text, p_limit integer)
returns table (id uuid, audience text, kind text, establishment_id uuid, appointment_id uuid, data jsonb,
  created_at timestamptz, read_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select n.id, n.audience, n.kind, n.establishment_id, n.appointment_id, n.data, n.created_at, n.read_at
  from private.notifications n
  where n.user_id = auth.uid()
    and (coalesce(p_audience, '') = '' or n.audience = p_audience)
    and n.created_at > now() - interval '30 days'
  order by (n.read_at is null) desc, n.created_at desc
  limit least(greatest(coalesce(p_limit, 20), 1), 50);
$$;
create function public.my_notifications(p_audience text default '', p_limit integer default 20)
returns table (id uuid, audience text, kind text, establishment_id uuid, appointment_id uuid, data jsonb,
  created_at timestamptz, read_at timestamptz)
language sql stable security invoker set search_path = '' as $$ select * from private.my_notifications(p_audience, p_limit) $$;

-- Quantos avisos não vistos, por público ({"customer": n, "team": n}).
create function private.unread_notifications() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'customer', count(*) filter (where audience = 'customer'),
    'team', count(*) filter (where audience = 'team'))
  from private.notifications
  where user_id = auth.uid() and read_at is null and created_at > now() - interval '30 days';
$$;
create function public.unread_notifications() returns jsonb
language sql stable security invoker set search_path = '' as $$ select private.unread_notifications() $$;

-- Marca como visto: os avisos informados, ou todos de um público.
create function private.mark_notifications_read(p_ids uuid[], p_audience text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode = '42501'; end if;
  update private.notifications set read_at = now()
  where user_id = auth.uid() and read_at is null
    and ((p_ids is not null and id = any(p_ids)) or (p_ids is null and audience = p_audience));
end;
$$;
create function public.mark_notifications_read(p_ids uuid[] default null, p_audience text default 'customer') returns void
language sql security invoker set search_path = '' as $$ select private.mark_notifications_read(p_ids, p_audience) $$;

revoke all on function private.notify_appointment_change(),
  private.my_notifications(text, integer), public.my_notifications(text, integer),
  private.unread_notifications(), public.unread_notifications(),
  private.mark_notifications_read(uuid[], text), public.mark_notifications_read(uuid[], text)
from public, anon, authenticated;
grant execute on function
  private.my_notifications(text, integer), public.my_notifications(text, integer),
  private.unread_notifications(), public.unread_notifications(),
  private.mark_notifications_read(uuid[], text), public.mark_notifications_read(uuid[], text)
to authenticated;
