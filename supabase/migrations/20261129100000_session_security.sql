-- Segurança de sessão.
--  1) Ações sensíveis (PIX, equipe, assinaturas) exigem senha confirmada nos últimos 10 minutos.
--     Conferido no próprio token (claim "amr"), então vale mesmo fora do app.
--  2) Verificação em duas etapas: quem ativou só tem acesso de dono/funcionário/administração
--     com o token em nível aal2 (senha + código).
--  3) Senhas criadas pelo banco (conta do funcionário) seguem a regra de senha forte.

-- Última autenticação forte (senha ou código) do token atual, em segundos desde 1970.
create function private.last_strong_auth() returns bigint
language sql stable security definer set search_path = '' as $$
  select max((item ->> 'timestamp')::bigint)
  from jsonb_array_elements(coalesce(auth.jwt() -> 'amr', '[]'::jsonb)) item
  where item ->> 'method' in ('password', 'totp', 'otp', 'recovery');
$$;

create function private.require_recent_auth() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode = '42501'; end if;
  if coalesce(private.last_strong_auth(), 0) < extract(epoch from now()) - 600 then
    raise exception 'REAUTH_REQUIRED: confirme sua senha para continuar.' using errcode = '42501';
  end if;
end;
$$;

-- Duas etapas: se a pessoa tem um fator verificado, o token precisa estar em aal2.
create function private.mfa_ok() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is null
    or coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
    or not exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified');
$$;

create function private.require_strong_password(p_password text) returns void
language plpgsql immutable set search_path = '' as $$
begin
  if p_password is not null and (char_length(p_password) < 10 or p_password !~ '[a-z]' or p_password !~ '[A-Z]' or p_password !~ '[0-9]') then
    raise exception 'A senha precisa ter pelo menos 10 caracteres, com letra maiúscula, letra minúscula e número.' using errcode = '22023';
  end if;
end;
$$;

create or replace function private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and private.mfa_ok()
    and exists (select 1 from private.platform_admins where user_id = auth.uid());
$$;

create or replace function private.is_space_owner(p_space uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and (private.is_admin() or (private.mfa_ok() and exists (
    select 1 from public.establishment_members
    where establishment_id = p_space and user_id = auth.uid() and permission = 'owner')));
$$;

create or replace function private.is_my_professional(p_professional uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and private.mfa_ok() and exists (
    select 1 from private.professional_accounts where professional_id = p_professional and user_id = auth.uid());
$$;

create or replace function private.can_access(p_space uuid, p_write boolean default false) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare v_member boolean;
begin
  if auth.uid() is null then return false; end if;
  if private.is_admin() then return true; end if;
  if not private.mfa_ok() then return false; end if;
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

-- Ações sensíveis: senha confirmada há no máximo 10 minutos.
create or replace function public.save_space_payment_settings(
  p_space uuid, p_enabled boolean, p_pix_key_type text, p_pix_key text, p_pix_holder text, p_pix_city text,
  p_deposit_percent integer, p_whatsapp text, p_instructions text
) returns void language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.save_space_payment_settings(p_space, p_enabled, p_pix_key_type, p_pix_key, p_pix_holder, p_pix_city, p_deposit_percent, p_whatsapp, p_instructions);
$$;

create or replace function public.admin_save_platform_settings(
  p_trial_days integer, p_grace_days integer, p_plan_name text, p_price_cents integer, p_period_days integer,
  p_pix_key_type text, p_pix_key text, p_pix_holder text, p_pix_city text, p_instructions text, p_support text
) returns void language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.admin_save_platform_settings(p_trial_days, p_grace_days, p_plan_name, p_price_cents, p_period_days,
    p_pix_key_type, p_pix_key, p_pix_holder, p_pix_city, p_instructions, p_support);
$$;

create or replace function public.admin_set_billing(p_space uuid, p_action text, p_days integer default null, p_until date default null, p_note text default '')
returns void language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.admin_set_billing(p_space, p_action, p_days, p_until, p_note);
$$;

create or replace function public.give_professional_access(p_professional uuid, p_email text, p_password text default null)
returns text language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.require_strong_password(p_password);
  select private.give_professional_access(p_professional, p_email, p_password);
$$;

create or replace function public.remove_professional_access(p_professional uuid) returns void
language sql security invoker set search_path = '' as $$
  select private.require_recent_auth();
  select private.remove_professional_access(p_professional);
$$;

revoke all on function private.last_strong_auth(), private.require_recent_auth(), private.mfa_ok(),
  private.require_strong_password(text) from public, anon, authenticated;
grant execute on function private.require_recent_auth(), private.require_strong_password(text), private.mfa_ok()
  to authenticated;
grant execute on function private.mfa_ok() to anon;
