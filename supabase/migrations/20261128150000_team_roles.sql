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
