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
