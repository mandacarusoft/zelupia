-- Uma conta, um aparelho por vez (vale para todas as contas).
-- Cada login (senha, código, link) vira a sessão ativa da conta; a sessão anterior,
-- em outro aparelho, é derrubada. Abas do mesmo navegador usam a mesma sessão e continuam juntas.
--
-- Onde a regra vale:
--   1. Hook "Custom Access Token" do Supabase Auth: marca a sessão ativa a cada login e recusa a
--      renovação do token de uma sessão que não é mais a ativa (o aparelho antigo cai).
--   2. Banco: private.mfa_ok() passa a exigir a sessão ativa, então painel do espaço, equipe e
--      administração recusam na hora qualquer ação vinda do aparelho antigo.
--   3. App: public.session_active() é consultada a cada poucos segundos; se a sessão caiu,
--      o app sai e avisa a pessoa.

create table private.active_sessions (
  user_id uuid primary key references auth.users(id) on delete cascade,
  session_id uuid not null,
  updated_at timestamptz not null default now()
);
alter table private.active_sessions enable row level security;
revoke all on private.active_sessions from public, anon, authenticated;

-- Sessão do token atual (claim session_id do JWT do Supabase).
create function private.current_session_id() returns uuid
language sql stable set search_path = '' as $$
  select nullif(auth.jwt() ->> 'session_id', '')::uuid;
$$;

-- Verdadeiro se o token pertence à sessão ativa da conta (ou não tem sessão: anônimo/serviço).
create function private.session_ok() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is null or private.current_session_id() is null or not exists (
    select 1 from private.active_sessions a
    where a.user_id = auth.uid() and a.session_id <> private.current_session_id());
$$;

-- Duas etapas + sessão ativa. Usada por is_admin, is_space_owner, is_my_professional e can_access.
create or replace function private.mfa_ok() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is null or (private.session_ok() and (
    coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
    or not exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified')));
$$;

-- App: a sessão deste aparelho ainda é a ativa?
create function public.session_active() returns boolean
language sql stable security invoker set search_path = '' as $$ select private.session_ok() $$;

-- "Sair de todos os aparelhos": nenhuma sessão atual continua valendo.
create function private.end_all_sessions() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode = '42501'; end if;
  insert into private.active_sessions (user_id, session_id, updated_at)
  values (auth.uid(), gen_random_uuid(), now())
  on conflict (user_id) do update set session_id = excluded.session_id, updated_at = now();
end;
$$;
create function public.end_all_sessions() returns void
language sql security invoker set search_path = '' as $$ select private.end_all_sessions() $$;

-- Reforço do app logo após o login (caso o hook não esteja ligado no servidor):
-- a sessão vira a ativa só se o login dela for mais recente que a última troca de sessão.
-- Um aparelho antigo não consegue "pegar de volta" a conta, porque o login dele é anterior.
create function private.claim_session() returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  v_session uuid := private.current_session_id();
  v_login timestamptz := to_timestamp((
    select max((item ->> 'timestamp')::bigint)
    from jsonb_array_elements(coalesce(auth.jwt() -> 'amr', '[]'::jsonb)) item));
begin
  if auth.uid() is null or v_session is null or v_login is null then return false; end if;
  insert into private.active_sessions as a (user_id, session_id, updated_at)
  values (auth.uid(), v_session, now())
  on conflict (user_id) do update set session_id = excluded.session_id, updated_at = now()
  where a.session_id = excluded.session_id or a.updated_at <= v_login;
  return private.session_ok();
end;
$$;
create function public.claim_session() returns boolean
language sql security invoker set search_path = '' as $$ select private.claim_session() $$;

-- Hook do Supabase Auth, chamado sempre que um token é emitido.
--   Login (qualquer método, exceto renovação): esta sessão passa a ser a ativa.
--   Renovação (token_refresh): só a sessão ativa renova; as outras recebem erro e saem.
create function private.hook_custom_access_token(event jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := (event ->> 'user_id')::uuid;
  v_session uuid := nullif(event -> 'claims' ->> 'session_id', '')::uuid;
  v_active uuid;
begin
  if v_user is null or v_session is null then
    return jsonb_build_object('claims', event -> 'claims');
  end if;
  if coalesce(event ->> 'authentication_method', '') = 'token_refresh' then
    select session_id into v_active from private.active_sessions where user_id = v_user for update;
    if v_active is null then
      -- Sessão aberta antes desta regra existir: passa a ser a ativa.
      insert into private.active_sessions (user_id, session_id) values (v_user, v_session)
      on conflict (user_id) do nothing;
    elsif v_active <> v_session then
      return jsonb_build_object('error', jsonb_build_object(
        'http_code', 403,
        'message', 'Sua conta foi acessada em outro aparelho. Entre de novo para continuar.'));
    end if;
  else
    insert into private.active_sessions (user_id, session_id, updated_at) values (v_user, v_session, now())
    on conflict (user_id) do update set session_id = excluded.session_id, updated_at = now();
  end if;
  return jsonb_build_object('claims', event -> 'claims');
end;
$$;

revoke all on function private.current_session_id(), private.session_ok(), public.session_active(),
  private.claim_session(), public.claim_session(),
  private.end_all_sessions(), public.end_all_sessions(), private.hook_custom_access_token(jsonb)
from public, anon, authenticated;
grant execute on function private.current_session_id(), private.session_ok() to anon, authenticated;
grant execute on function public.session_active(), private.end_all_sessions(), public.end_all_sessions(),
  private.claim_session(), public.claim_session() to authenticated;
-- Só o servidor de login (supabase_auth_admin) chama o hook.
grant select, insert, update on private.active_sessions to supabase_auth_admin;
grant execute on function private.hook_custom_access_token(jsonb) to supabase_auth_admin;
