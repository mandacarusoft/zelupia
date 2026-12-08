-- Zelupia: todas as migrations novas para o Supabase de produção, num arquivo só.
-- Pode rodar mesmo que algumas já tenham sido aplicadas: cada uma só roda se ainda não estiver
-- registrada no histórico (supabase_migrations.schema_migrations). Tudo numa transação:
-- se algo falhar, nada muda.
begin;

-- ===== 20261130120536_enforce_admin_mfa =====
do $mig_runner$
begin
  if exists (select 1 from supabase_migrations.schema_migrations where version = '20261130120536') then
    raise notice 'Já aplicada: 20261130120536_enforce_admin_mfa';
  else
    execute $mig$-- A identidade administrativa permite apenas descobrir o próprio papel para cadastrar MFA.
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
$mig$;
    insert into supabase_migrations.schema_migrations (version, name) values ('20261130120536', 'enforce_admin_mfa');
    raise notice 'Aplicada agora: 20261130120536_enforce_admin_mfa';
  end if;
end;
$mig_runner$;

-- ===== 20261205220000_jpeg_images_for_iphone =====
do $mig_runner$
begin
  if exists (select 1 from supabase_migrations.schema_migrations where version = '20261205220000') then
    raise notice 'Já aplicada: 20261205220000_jpeg_images_for_iphone';
  else
    execute $mig$-- Fotos enviadas pelo iPhone/iPad.
-- Os navegadores do iPhone (Safari e todos os outros, que usam o motor do Safari) não gravam
-- imagens em WebP: o app converte para JPEG nesses aparelhos. Foto de perfil e foto do
-- profissional passam a aceitar .jpg, além de .webp. Capa e logo do espaço já aceitavam.

-- Foto de perfil da conta.
update storage.buckets set allowed_mime_types = array['image/webp', 'image/jpeg'] where id = 'avatars';

drop policy avatars_insert on storage.objects;
create policy avatars_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'avatars'
  and name ~ '^[0-9a-f-]{36}/avatar-[0-9a-f-]{36}\.(webp|jpg)$'
  and split_part(name, '/', 1) = auth.uid()::text
);

alter table public.profiles drop constraint profiles_avatar_path_check;
alter table public.profiles add constraint profiles_avatar_path_check check (
  avatar_path is null or (avatar_path ~ '^[0-9a-f-]{36}/avatar-[0-9a-f-]{36}\.(webp|jpg)$' and split_part(avatar_path, '/', 1) = id::text)
);

create or replace function private.set_my_avatar(p_path text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_old text;
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode = '42501'; end if;
  if p_path is not null then
    if p_path !~ ('^' || auth.uid()::text || '/avatar-[0-9a-f-]{36}\.(webp|jpg)$') then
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

-- Foto do profissional (bucket space-images, que já aceita JPEG).
alter table public.professionals drop constraint professionals_photo_path_check;
alter table public.professionals add constraint professionals_photo_path_check check (
  photo_path is null or (
    photo_path ~ '^[0-9a-f-]{36}/professional-[0-9a-f-]{36}\.(webp|jpg)$'
    and split_part(photo_path, '/', 1) = establishment_id::text
  )
);

drop policy space_images_insert on storage.objects;
create policy space_images_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'space-images'
  and (
    name ~ '^[0-9a-f-]{36}/(cover|logo)-[0-9a-f-]{36}\.(webp|jpg|png)$'
    or name ~ '^[0-9a-f-]{36}/professional-[0-9a-f-]{36}\.(webp|jpg)$'
  )
  and private.can_access((storage.foldername(name))[1]::uuid, true)
);

create or replace function private.set_professional_photo(p_professional uuid, p_path text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_space uuid; v_old text;
begin
  select establishment_id, photo_path into v_space, v_old from public.professionals where id = p_professional for update;
  if v_space is null then raise exception 'Profissional não encontrado.' using errcode = '22023'; end if;
  if not private.can_access(v_space, true) then raise exception 'Sem permissão para alterar este profissional.' using errcode = '42501'; end if;
  if p_path is not null then
    if p_path !~ ('^' || v_space::text || '/professional-[0-9a-f-]{36}\.(webp|jpg)$') then
      raise exception 'Arquivo não pertence a este espaço.' using errcode = '22023';
    end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'space-images' and o.name = p_path) then
      raise exception 'Envie a imagem antes de salvá-la.' using errcode = '22023';
    end if;
  end if;
  update public.professionals set photo_path = p_path where id = p_professional;
  perform private.audit('professional.photo', p_professional, v_space);
  return case when v_old is distinct from p_path then v_old end;
end;
$$;
$mig$;
    insert into supabase_migrations.schema_migrations (version, name) values ('20261205220000', 'jpeg_images_for_iphone');
    raise notice 'Aplicada agora: 20261205220000_jpeg_images_for_iphone';
  end if;
end;
$mig_runner$;

-- ===== 20261205230000_space_trash_category_style =====
do $mig_runner$
begin
  if exists (select 1 from supabase_migrations.schema_migrations where version = '20261205230000') then
    raise notice 'Já aplicada: 20261205230000_space_trash_category_style';
  else
    execute $mig$-- 1) Lixeira de espaços: o Super Admin exclui um espaço (vai para a lixeira, some de tudo e pode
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
$mig$;
    insert into supabase_migrations.schema_migrations (version, name) values ('20261205230000', 'space_trash_category_style');
    raise notice 'Aplicada agora: 20261205230000_space_trash_category_style';
  end if;
end;
$mig_runner$;

-- ===== 20261206000000_friendly_space_links =====
do $mig_runner$
begin
  if exists (select 1 from supabase_migrations.schema_migrations where version = '20261206000000') then
    raise notice 'Já aplicada: 20261206000000_friendly_space_links';
  else
    execute $mig$-- Link amigável do espaço: /espacos/<nome-do-espaco> no lugar de /espacos/espaco-<uuid>.
--   * gerado a partir do nome (sem acento, minúsculas, hífen); se repetir, entra a cidade e depois um número;
--   * não muda sozinho quando o nome do espaço muda (não quebra links divulgados);
--   * o dono pode editar o link em "Meu espaço";
--   * links antigos continuam funcionando: o app consulta resolve_space_slug e redireciona.

create function private.slugify(p_text text) returns text
language sql immutable set search_path = '' as $$
  select left(trim(both '-' from regexp_replace(
    lower(translate(coalesce(p_text, ''),
      'áàâãäåÁÀÂÃÄÅéèêëÉÈÊËíìîïÍÌÎÏóòôõöÓÒÔÕÖúùûüÚÙÛÜçÇñÑ',
      'aaaaaaaaaaaaeeeeeeeeiiiiiiiioooooooooouuuuuuuuccnn')),
    '[^a-z0-9]+', '-', 'g')), 60);
$$;

-- Primeiro link livre: nome, nome-cidade, nome-cidade-2, ...
create function private.unique_space_slug(p_name text, p_city text, p_space uuid) returns text
language plpgsql stable security definer set search_path = '' as $$
declare
  v_base text := trim(both '-' from left(private.slugify(p_name), 50));
  v_try text;
  n integer := 1;
begin
  if char_length(v_base) < 3 then v_base := trim(both '-' from 'espaco-' || v_base); end if;
  v_try := v_base;
  if not private.space_slug_taken(v_try, p_space) then return v_try; end if;
  v_base := trim(both '-' from left(v_base || '-' || private.slugify(p_city), 56));
  v_try := v_base;
  while private.space_slug_taken(v_try, p_space) loop
    n := n + 1;
    v_try := v_base || '-' || n;
  end loop;
  return v_try;
end;
$$;

-- Links antigos de cada espaço (para redirecionar quem abrir um link já compartilhado).
create table private.space_slug_history (
  slug text primary key,
  establishment_id uuid not null references public.establishments(id) on delete cascade,
  replaced_at timestamptz not null default now()
);
alter table private.space_slug_history enable row level security;
revoke all on private.space_slug_history from public, anon, authenticated;

create function private.space_slug_taken(p_slug text, p_space uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.establishments where slug = p_slug and id is distinct from p_space)
    or exists (select 1 from private.space_slug_history where slug = p_slug and establishment_id is distinct from p_space);
$$;

-- Espaço novo (que nasce com o link técnico espaco-<uuid>) já ganha o link amigável.
create function private.friendly_slug_on_insert() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.slug is null or new.slug ~ '^espaco-[0-9a-f-]{36}$' then
    new.slug := private.unique_space_slug(new.name, new.city, new.id);
  end if;
  return new;
end;
$$;
create trigger establishments_friendly_slug before insert on public.establishments
for each row execute function private.friendly_slug_on_insert();

-- Guarda o link anterior sempre que o link muda.
create function private.remember_old_slug() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.slug is distinct from old.slug then
    insert into private.space_slug_history (slug, establishment_id) values (old.slug, old.id)
    on conflict (slug) do update set establishment_id = excluded.establishment_id, replaced_at = now();
    delete from private.space_slug_history where slug = new.slug;
  end if;
  return null;
end;
$$;
create trigger establishments_remember_slug after update of slug on public.establishments
for each row execute function private.remember_old_slug();

-- Espaços que já existem com o link técnico ganham o link amigável (o antigo continua funcionando).
do $$
declare r record;
begin
  for r in select id, name, city from public.establishments where slug ~ '^espaco-[0-9a-f-]{36}$' order by created_at, id loop
    update public.establishments set slug = private.unique_space_slug(r.name, r.city, r.id) where id = r.id;
  end loop;
end;
$$;

-- Link antigo -> link atual (para o app redirecionar). Nulo se não existir.
create function private.resolve_space_slug(p_slug text) returns text
language sql stable security definer set search_path = '' as $$
  select e.slug from private.space_slug_history h
  join public.establishments e on e.id = h.establishment_id and e.deleted_at is null
  where h.slug = left(p_slug, 120)
  limit 1;
$$;
create function public.resolve_space_slug(p_slug text) returns text
language sql stable security invoker set search_path = '' as $$ select private.resolve_space_slug(p_slug) $$;

-- Dono edita o link do espaço.
create function private.set_space_slug(p_space uuid, p_slug text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_slug text := lower(btrim(coalesce(p_slug, '')));
begin
  if not private.can_access(p_space, true) then
    raise exception 'Somente o dono do espaço altera o link.' using errcode = '42501';
  end if;
  if v_slug !~ '^[a-z0-9]+(-[a-z0-9]+)*$' or char_length(v_slug) not between 3 and 60 then
    raise exception 'Use de 3 a 60 caracteres: letras minúsculas sem acento, números e hífen (ex.: studio-bella).'
      using errcode = '22023';
  end if;
  if private.space_slug_taken(v_slug, p_space) then
    raise exception 'Esse link já está em uso por outro espaço. Escolha outro.' using errcode = '22023';
  end if;
  update public.establishments set slug = v_slug where id = p_space and slug is distinct from v_slug;
  perform private.audit('space.link', p_space, p_space);
  return v_slug;
end;
$$;
create function public.set_space_slug(p_space uuid, p_slug text) returns text
language sql security invoker set search_path = '' as $$ select private.set_space_slug(p_space, p_slug) $$;

revoke all on function private.slugify(text), private.unique_space_slug(text, text, uuid), private.space_slug_taken(text, uuid),
  private.friendly_slug_on_insert(), private.remember_old_slug(), private.resolve_space_slug(text), public.resolve_space_slug(text),
  private.set_space_slug(uuid, text), public.set_space_slug(uuid, text)
from public, anon, authenticated;
grant execute on function private.resolve_space_slug(text), public.resolve_space_slug(text) to anon, authenticated;
grant execute on function private.set_space_slug(uuid, text), public.set_space_slug(uuid, text) to authenticated;
$mig$;
    insert into supabase_migrations.schema_migrations (version, name) values ('20261206000000', 'friendly_space_links');
    raise notice 'Aplicada agora: 20261206000000_friendly_space_links';
  end if;
end;
$mig_runner$;

-- ===== 20261206010000_hide_trashed_spaces =====
do $mig_runner$
begin
  if exists (select 1 from supabase_migrations.schema_migrations where version = '20261206010000') then
    raise notice 'Já aplicada: 20261206010000_hide_trashed_spaces';
  else
    execute $mig$-- Espaço na lixeira some do catálogo para todo mundo.
-- O catálogo usa as regras de leitura da tabela; para quem está logado como Super Admin
-- (ou faz parte da equipe do espaço) essas regras liberam o espaço. Agora a busca e a
-- lista de cidades ignoram explicitamente os espaços da lixeira.

CREATE OR REPLACE FUNCTION public.search_catalog(p_city text, p_query text DEFAULT ''::text, p_category text DEFAULT ''::text, p_sort text DEFAULT 'name'::text, p_limit integer DEFAULT 12, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, slug text, name text, category_id text, city text, neighborhood text, description text, image_path text, cover_path text, logo_path text, is_demo boolean, price_cents integer, total_count bigint)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with matching as (
    select e.id, e.slug, e.name, e.category_id, e.city, e.neighborhood, e.description, e.image_path, e.cover_path, e.logo_path, e.is_demo,
      (select min(s.price_cents) from public.services s where s.establishment_id = e.id and s.active) as price_cents
    from public.establishments e
    where e.published and e.deleted_at is null and e.city = p_city
      and (coalesce(p_category, '') = '' or e.category_id = p_category or exists (select 1 from public.services s where s.establishment_id = e.id and s.category_id = p_category and s.active))
      and (btrim(coalesce(p_query, '')) = '' or position(extensions.unaccent(lower(btrim(left(p_query, 160)))) in extensions.unaccent(lower(e.name || ' ' || e.description || ' ' || e.neighborhood))) > 0
        or exists (select 1 from public.services s join public.categories c on c.id = s.category_id where s.establishment_id = e.id and s.active and position(extensions.unaccent(lower(btrim(left(p_query, 160)))) in extensions.unaccent(lower(s.name || ' ' || s.description || ' ' || c.name))) > 0))
  )
  select matching.*, count(*) over () as total_count from matching
  order by case when p_sort = 'price' then matching.price_cents end asc nulls last, matching.name, matching.id
  limit least(greatest(coalesce(p_limit, 12), 1), 24) offset least(greatest(coalesce(p_offset, 0), 0), 10000);
$function$;

CREATE OR REPLACE FUNCTION public.catalog_cities()
 RETURNS TABLE(city text, state_code text)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select distinct e.city,e.state_code from public.establishments e where e.published and e.deleted_at is null and e.review_status='approved' order by e.city,e.state_code limit 100;
$function$;
$mig$;
    insert into supabase_migrations.schema_migrations (version, name) values ('20261206010000', 'hide_trashed_spaces');
    raise notice 'Aplicada agora: 20261206010000_hide_trashed_spaces';
  end if;
end;
$mig_runner$;

commit;

-- Conferência: deve listar as 5 versões acima.
select version, name from supabase_migrations.schema_migrations where version >= '20261130120536' order by version;
