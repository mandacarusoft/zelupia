-- Junta as duas regras para a administração:
--   * 20261130120536_enforce_admin_mfa: Super Admin só age com MFA verificado e token aal2;
--   * 20261130110000_single_session: uma conta, um aparelho por vez.
-- A migration de MFA da administração (posterior) reescreveu private.is_admin() sem a checagem
-- de sessão ativa; aqui ela volta, mantendo a exigência de MFA.
create or replace function private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_platform_admin()
    and coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
    and exists (select 1 from auth.mfa_factors where user_id = auth.uid() and status = 'verified')
    and private.session_ok();
$$;
