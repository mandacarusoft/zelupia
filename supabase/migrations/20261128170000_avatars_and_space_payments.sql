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
