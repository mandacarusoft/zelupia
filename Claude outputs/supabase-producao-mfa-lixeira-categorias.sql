begin;

-- ===== 1/2: 20261130120536_enforce_admin_mfa (estava faltando em produção) =====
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

-- ===== 2/2: 20261205230000_space_trash_category_style =====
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

-- Registra as duas migrations no histórico, para o Supabase CLI não tentar aplicar de novo
insert into supabase_migrations.schema_migrations (version, name) values
  ('20261130120536', 'enforce_admin_mfa'),
  ('20261205230000', 'space_trash_category_style')
on conflict (version) do nothing;

commit;
