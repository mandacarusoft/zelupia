-- Uma conta, um aparelho + verificação em duas etapas.
-- Conta com duas etapas ativada: só a senha NÃO derruba o aparelho atual. A troca de aparelho
-- acontece quando o login novo acerta o código (token em aal2). Quem digitou só a senha fica
-- na tela do código sem tirar ninguém do ar.
-- Aviso: se alguém acertar a senha e não concluir o código em 3 minutos, o aparelho ativo
-- recebe um alerta ("Alguém digitou sua senha em outro aparelho").

-- Tentativas de login que pararam na tela do código (uma por conta, a mais recente).
create table private.pending_logins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  session_id uuid not null,
  attempted_at timestamptz not null default now()
);
alter table private.pending_logins enable row level security;
revoke all on private.pending_logins from public, anon, authenticated;

create function private.has_mfa(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from auth.mfa_factors f where f.user_id = p_user and f.status = 'verified');
$$;

-- Sessão que ainda espera o código: não é a ativa, mas também não é "derrubada".
-- (Sem o código ela não acessa nada: private.mfa_ok() continua exigindo aal2.)
create or replace function private.session_ok() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is null or private.current_session_id() is null
    or (coalesce(auth.jwt() ->> 'aal', 'aal1') <> 'aal2' and private.has_mfa(auth.uid()))
    or not exists (
      select 1 from private.active_sessions a
      where a.user_id = auth.uid() and a.session_id <> private.current_session_id());
$$;

-- Marca a sessão como ativa; com duas etapas, só depois do código.
create function private.activate_session(p_user uuid, p_session uuid, p_aal text) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if private.has_mfa(p_user) and coalesce(p_aal, 'aal1') <> 'aal2' then
    insert into private.pending_logins (user_id, session_id, attempted_at) values (p_user, p_session, now())
    on conflict (user_id) do update set session_id = excluded.session_id, attempted_at = now();
    return false;
  end if;
  insert into private.active_sessions (user_id, session_id, updated_at) values (p_user, p_session, now())
  on conflict (user_id) do update set session_id = excluded.session_id, updated_at = now();
  delete from private.pending_logins where user_id = p_user and session_id = p_session;
  return true;
end;
$$;

create or replace function private.hook_custom_access_token(event jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := (event ->> 'user_id')::uuid;
  v_session uuid := nullif(event -> 'claims' ->> 'session_id', '')::uuid;
  v_aal text := event -> 'claims' ->> 'aal';
  v_active uuid;
begin
  if v_user is null or v_session is null then
    return jsonb_build_object('claims', event -> 'claims');
  end if;
  if coalesce(event ->> 'authentication_method', '') = 'token_refresh' then
    select session_id into v_active from private.active_sessions where user_id = v_user for update;
    if v_active is null then
      perform private.activate_session(v_user, v_session, v_aal);
    elsif v_active <> v_session then
      return jsonb_build_object('error', jsonb_build_object(
        'http_code', 403,
        'message', 'Sua conta foi acessada em outro aparelho. Entre de novo para continuar.'));
    end if;
  else
    perform private.activate_session(v_user, v_session, v_aal);
  end if;
  return jsonb_build_object('claims', event -> 'claims');
end;
$$;

create or replace function private.claim_session() returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  v_session uuid := private.current_session_id();
  v_aal text := coalesce(auth.jwt() ->> 'aal', 'aal1');
  v_login timestamptz := to_timestamp((
    select max((item ->> 'timestamp')::bigint)
    from jsonb_array_elements(coalesce(auth.jwt() -> 'amr', '[]'::jsonb)) item));
  v_active private.active_sessions;
begin
  if auth.uid() is null or v_session is null or v_login is null then return false; end if;
  select * into v_active from private.active_sessions where user_id = auth.uid();
  -- Aparelho antigo não pega a conta de volta: o login dele é anterior à última troca.
  if v_active.user_id is not null and v_active.session_id <> v_session and v_active.updated_at > v_login then
    return private.session_ok();
  end if;
  perform private.activate_session(auth.uid(), v_session, v_aal);
  return private.session_ok();
end;
$$;

-- Situação desta sessão para o app: ainda ativa? Alguém parou na tela do código há mais de 3 min?
create function private.session_status() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_alert timestamptz;
begin
  if auth.uid() is null then return jsonb_build_object('active', true, 'alert_at', null); end if;
  if coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2' or not private.has_mfa(auth.uid()) then
    select p.attempted_at into v_alert from private.pending_logins p
    where p.user_id = auth.uid() and p.session_id is distinct from private.current_session_id()
      and p.attempted_at < now() - interval '3 minutes' and p.attempted_at > now() - interval '7 days';
  end if;
  return jsonb_build_object('active', private.session_ok(), 'alert_at', v_alert);
end;
$$;
create function public.session_status() returns jsonb
language sql stable security invoker set search_path = '' as $$ select private.session_status() $$;

-- "Fui eu" / depois de tratar o aviso.
create function private.dismiss_login_alert() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode = '42501'; end if;
  delete from private.pending_logins where user_id = auth.uid();
end;
$$;
create function public.dismiss_login_alert() returns void
language sql security invoker set search_path = '' as $$ select private.dismiss_login_alert() $$;

revoke all on function private.has_mfa(uuid), private.activate_session(uuid, uuid, text),
  private.session_status(), public.session_status(), private.dismiss_login_alert(), public.dismiss_login_alert()
from public, anon, authenticated;
grant execute on function private.has_mfa(uuid) to anon, authenticated;
grant execute on function private.session_status(), public.session_status(),
  private.dismiss_login_alert(), public.dismiss_login_alert() to authenticated;
grant select, insert, update, delete on private.pending_logins to supabase_auth_admin;
grant delete on private.active_sessions to supabase_auth_admin;
grant execute on function private.has_mfa(uuid), private.activate_session(uuid, uuid, text) to supabase_auth_admin;
