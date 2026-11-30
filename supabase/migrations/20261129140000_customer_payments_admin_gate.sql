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
