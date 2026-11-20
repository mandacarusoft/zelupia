-- Perfil criado pelo próprio banco ao cadastrar o usuário no Auth.
-- Antes o navegador inseria o perfil logo após o signUp, o que falhava quando a
-- confirmação de e-mail está ativa (sem sessão) e perdia o telefone informado.
-- Dados vêm de raw_user_meta_data (options.data do signUp) e são saneados aqui.
create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_name text := btrim(coalesce(new.raw_user_meta_data ->> 'display_name', ''));
  v_phone text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'phone', '')), '');
begin
  if v_name = '' then v_name := split_part(coalesce(new.email, ''), '@', 1); end if;
  if btrim(v_name) = '' then v_name := 'Cliente Zelupia'; end if;
  v_name := left(v_name, 120);
  if v_phone is not null and char_length(v_phone) not between 8 and 30 then v_phone := null; end if;
  insert into public.profiles (id, display_name, phone)
  values (new.id, v_name, v_phone)
  on conflict (id) do nothing;
  return new;
end;
$$;
revoke all on function private.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
after insert on auth.users
for each row execute function private.handle_new_user();

-- Contas locais antigas que ficaram sem perfil.
insert into public.profiles (id, display_name)
select u.id, coalesce(nullif(left(btrim(u.raw_user_meta_data ->> 'display_name'), 120), ''), nullif(split_part(coalesce(u.email, ''), '@', 1), ''), 'Cliente Zelupia')
from auth.users u
where not exists (select 1 from public.profiles p where p.id = u.id)
on conflict (id) do nothing;
