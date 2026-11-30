-- Bloqueio por tentativas: 5 senhas erradas seguidas na mesma conta bloqueiam o login por 2 minutos.
-- Feito pelo hook "Password Verification Attempt" do Supabase Auth: roda no servidor de login,
-- então vale para qualquer tentativa (app, API ou script). Ver [auth.hook.password_verification_attempt].

create table private.login_attempts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  failures integer not null default 0,
  last_failure_at timestamptz,
  locked_until timestamptz
);
alter table private.login_attempts enable row level security;
revoke all on private.login_attempts from public, anon, authenticated;

create function private.hook_password_verification_attempt(event jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := (event ->> 'user_id')::uuid;
  v_valid boolean := coalesce((event ->> 'valid')::boolean, false);
  v_row private.login_attempts;
  v_max constant integer := 5;
  v_lock constant interval := interval '2 minutes';
  v_window constant interval := interval '15 minutes'; -- erros dentro desta janela somam
begin
  select * into v_row from private.login_attempts where user_id = v_user for update;

  -- Conta bloqueada: recusa mesmo com a senha certa até o fim do bloqueio (2 minutos).
  if v_row.locked_until is not null and v_row.locked_until > now() then
    return jsonb_build_object(
      'decision', 'reject',
      'message', 'Muitas tentativas de senha. Por segurança, esta conta está bloqueada por 2 minutos. Tente de novo em seguida.',
      'should_logout_user', false);
  end if;

  if v_valid then
    delete from private.login_attempts where user_id = v_user;
    return jsonb_build_object('decision', 'continue');
  end if;

  -- Senha errada: conta a falha (zera a contagem se a última foi há mais de 15 minutos ou após um bloqueio).
  insert into private.login_attempts (user_id, failures, last_failure_at, locked_until)
  values (v_user, 1, now(), null)
  on conflict (user_id) do update set
    failures = case
      when private.login_attempts.last_failure_at < now() - v_window or private.login_attempts.locked_until is not null then 1
      else private.login_attempts.failures + 1 end,
    last_failure_at = now(),
    locked_until = null
  returning * into v_row;

  if v_row.failures >= v_max then
    update private.login_attempts set locked_until = now() + v_lock where user_id = v_user;
    return jsonb_build_object(
      'decision', 'reject',
      'message', 'Muitas tentativas de senha. Por segurança, esta conta está bloqueada por 2 minutos. Tente de novo em seguida.',
      'should_logout_user', false);
  end if;
  return jsonb_build_object('decision', 'continue');
end;
$$;

-- Só o servidor de login (supabase_auth_admin) chama o hook (no schema private, fora da API).
grant usage on schema private to supabase_auth_admin;
grant select, insert, update, delete on private.login_attempts to supabase_auth_admin;
revoke all on function private.hook_password_verification_attempt(jsonb) from public, anon, authenticated;
grant execute on function private.hook_password_verification_attempt(jsonb) to supabase_auth_admin;
