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
