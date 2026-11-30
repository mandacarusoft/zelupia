-- Endereço completo do espaço, validado por CEP (ViaCEP) e cidade oficial do IBGE.
-- O navegador consulta CEP/IBGE e envia o código IBGE do município; o banco confere
-- formato do CEP, a UF e se o código IBGE pertence à UF informada.

alter table public.establishments
  add column postal_code text check (postal_code is null or postal_code ~ '^\d{8}$'),
  add column ibge_code text check (ibge_code is null or ibge_code ~ '^\d{7}$'),
  add column street text check (street is null or char_length(btrim(street)) between 2 and 150),
  add column street_number text check (street_number is null or char_length(btrim(street_number)) between 1 and 20);
comment on column public.establishments.postal_code is 'CEP (só dígitos). Endereço comercial público do espaço.';
comment on column public.establishments.ibge_code is 'Código IBGE do município (7 dígitos).';

-- Código IBGE de cada UF (2 primeiros dígitos do código do município).
create function private.uf_ibge_prefix(p_uf text) returns text
language sql immutable set search_path = '' as $$
  select case upper(p_uf)
    when 'RO' then '11' when 'AC' then '12' when 'AM' then '13' when 'RR' then '14' when 'PA' then '15'
    when 'AP' then '16' when 'TO' then '17' when 'MA' then '21' when 'PI' then '22' when 'CE' then '23'
    when 'RN' then '24' when 'PB' then '25' when 'PE' then '26' when 'AL' then '27' when 'SE' then '28'
    when 'BA' then '29' when 'MG' then '31' when 'ES' then '32' when 'RJ' then '33' when 'SP' then '35'
    when 'PR' then '41' when 'SC' then '42' when 'RS' then '43' when 'MS' then '50' when 'MT' then '51'
    when 'GO' then '52' when 'DF' then '53' end;
$$;

create function private.save_space_address(
  p_space uuid, p_postal_code text, p_state text, p_city text, p_ibge text,
  p_neighborhood text, p_street text, p_number text
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_cep text := regexp_replace(coalesce(p_postal_code, ''), '\D', '', 'g');
  v_uf text := upper(btrim(coalesce(p_state, '')));
  v_prefix text := private.uf_ibge_prefix(v_uf);
begin
  if not private.can_access(p_space, true) then raise exception 'Sem permissão para alterar este espaço.' using errcode = '42501'; end if;
  if v_cep !~ '^\d{8}$' then raise exception 'Informe um CEP com 8 dígitos.' using errcode = '22023'; end if;
  if v_prefix is null then raise exception 'Estado (UF) inválido.' using errcode = '22023'; end if;
  if coalesce(p_ibge, '') !~ '^\d{7}$' or left(p_ibge, 2) <> v_prefix then
    raise exception 'Escolha a cidade na lista oficial do IBGE para o estado informado.' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_city, ''))) not between 2 and 100 then raise exception 'Cidade inválida.' using errcode = '22023'; end if;
  if char_length(btrim(coalesce(p_neighborhood, ''))) not between 2 and 100 then raise exception 'Informe o bairro.' using errcode = '22023'; end if;
  if char_length(btrim(coalesce(p_street, ''))) not between 2 and 150 then raise exception 'Informe a rua.' using errcode = '22023'; end if;
  if char_length(btrim(coalesce(p_number, ''))) not between 1 and 20 then raise exception 'Informe o número (ou S/N).' using errcode = '22023'; end if;
  update public.establishments set
    postal_code = v_cep, state_code = v_uf, city = btrim(p_city), ibge_code = p_ibge,
    neighborhood = btrim(p_neighborhood), street = btrim(p_street), street_number = btrim(p_number)
  where id = p_space;
  perform private.audit('space.address', p_space, p_space);
end;
$$;
create function public.save_space_address(
  p_space uuid, p_postal_code text, p_state text, p_city text, p_ibge text,
  p_neighborhood text, p_street text, p_number text
) returns void language sql security invoker set search_path = '' as $$
  select private.save_space_address(p_space, p_postal_code, p_state, p_city, p_ibge, p_neighborhood, p_street, p_number)
$$;

revoke all on function private.uf_ibge_prefix(text),
  private.save_space_address(uuid, text, text, text, text, text, text, text),
  public.save_space_address(uuid, text, text, text, text, text, text, text)
from public, anon, authenticated;
grant execute on function private.save_space_address(uuid, text, text, text, text, text, text, text),
  public.save_space_address(uuid, text, text, text, text, text, text, text)
to authenticated;
