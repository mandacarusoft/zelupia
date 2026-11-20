-- Registro de aceite dos Termos de Uso e da Política de Privacidade (prova do consentimento)
-- e da autorização opcional de divulgação do estabelecimento em canais de marketing.
-- Tudo no schema private: não é exposto pela API; leitura e escrita somente pelas RPCs abaixo.

-- Versão vigente dos documentos legais. Ao publicar nova versão, criar migration que troque
-- este valor e atualizar LEGAL_VERSION em src/lib/legal.ts.
create function private.current_legal_version() returns text
language sql immutable set search_path = '' as $$ select '2026-11-20'::text $$;
grant execute on function private.current_legal_version() to authenticated;

create table private.legal_acceptances (
  id bigint generated always as identity primary key,
  -- Mantém a prova mesmo se a conta for excluída depois (user_id fica nulo).
  user_id uuid references auth.users(id) on delete set null,
  document text not null check (document in ('terms', 'privacy')),
  version text not null check (char_length(version) between 1 and 40),
  establishment_id uuid references public.establishments(id),
  context text not null check (context in ('signup', 'space_signup', 'reacceptance')),
  accepted_at timestamptz not null default now()
);
create index legal_acceptances_user_idx on private.legal_acceptances(user_id, document, version);
revoke all on private.legal_acceptances from public, anon, authenticated;

create table private.space_marketing_consent (
  establishment_id uuid primary key references public.establishments(id),
  granted boolean not null,
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);
revoke all on private.space_marketing_consent from public, anon, authenticated;

-- Cadastro: se o app enviou terms_version nos metadados do signUp, registra o aceite.
create or replace function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_name text := btrim(coalesce(new.raw_user_meta_data ->> 'display_name', ''));
  v_phone text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'phone', '')), '');
  v_terms text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'terms_version', '')), '');
begin
  if v_name = '' then v_name := split_part(coalesce(new.email, ''), '@', 1); end if;
  if btrim(v_name) = '' then v_name := 'Cliente Zelupia'; end if;
  v_name := left(v_name, 120);
  if v_phone is not null and char_length(v_phone) not between 8 and 30 then v_phone := null; end if;
  insert into public.profiles (id, display_name, phone)
  values (new.id, v_name, v_phone)
  on conflict (id) do nothing;
  if v_terms is not null then
    insert into private.legal_acceptances (user_id, document, version, context)
    values (new.id, 'terms', left(v_terms, 40), 'signup'), (new.id, 'privacy', left(v_terms, 40), 'signup');
  end if;
  return new;
end;
$$;

-- Situação do usuário logado em relação à versão vigente.
create function private.my_legal_status() returns table(current_version text, accepted boolean)
language sql stable security definer set search_path = '' as $$
  select private.current_legal_version(),
    exists (select 1 from private.legal_acceptances a where a.user_id = auth.uid() and a.document = 'terms' and a.version = private.current_legal_version())
    and exists (select 1 from private.legal_acceptances a where a.user_id = auth.uid() and a.document = 'privacy' and a.version = private.current_legal_version());
$$;
create function public.my_legal_status() returns table(current_version text, accepted boolean)
language sql stable security invoker set search_path = '' as $$ select * from private.my_legal_status() $$;

-- Aceite da versão vigente por quem já tem conta (contas antigas ou após atualização dos termos).
create function private.accept_legal_terms(p_version text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode = '42501'; end if;
  if p_version is distinct from private.current_legal_version() then
    raise exception 'Os termos foram atualizados. Recarregue a página e leia a versão atual.' using errcode = '22023';
  end if;
  insert into private.legal_acceptances (user_id, document, version, context)
  values (auth.uid(), 'terms', p_version, 'reacceptance'), (auth.uid(), 'privacy', p_version, 'reacceptance');
end;
$$;
create function public.accept_legal_terms(p_version text) returns void
language sql security invoker set search_path = '' as $$ select private.accept_legal_terms(p_version) $$;

-- Cadastro de espaço passa a exigir o aceite dos termos e registra a autorização de divulgação.
-- A versão antiga (sem aceite) é removida para que não seja possível contorná-lo.
drop function public.create_space(text, text, text, text);
create function private.create_space_with_terms(p_name text, p_category text, p_city text, p_neighborhood text, p_terms_version text, p_marketing boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if p_terms_version is distinct from private.current_legal_version() then
    raise exception 'Aceite os Termos de Uso e a Política de Privacidade vigentes para cadastrar o espaço.' using errcode = '22023';
  end if;
  v_id := private.create_space(p_name, p_category, p_city, p_neighborhood);
  insert into private.legal_acceptances (user_id, document, version, establishment_id, context)
  values (auth.uid(), 'terms', p_terms_version, v_id, 'space_signup'), (auth.uid(), 'privacy', p_terms_version, v_id, 'space_signup');
  insert into private.space_marketing_consent (establishment_id, granted, updated_by)
  values (v_id, coalesce(p_marketing, false), auth.uid());
  return v_id;
end;
$$;
create function public.create_space(p_name text, p_category text, p_city text, p_neighborhood text, p_terms_version text, p_marketing boolean default false)
returns uuid language sql security invoker set search_path = '' as $$
  select private.create_space_with_terms(p_name, p_category, p_city, p_neighborhood, p_terms_version, p_marketing)
$$;

-- Autorização de divulgação: leitura e revogação a qualquer momento por quem gerencia o espaço.
create function private.space_marketing_consent(p_space uuid) returns boolean
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.can_access(p_space, false) then raise exception 'Sem acesso a este espaço.' using errcode = '42501'; end if;
  return coalesce((select granted from private.space_marketing_consent where establishment_id = p_space), false);
end;
$$;
create function public.space_marketing_consent(p_space uuid) returns boolean
language sql stable security invoker set search_path = '' as $$ select private.space_marketing_consent(p_space) $$;

create function private.set_space_marketing_consent(p_space uuid, p_granted boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.can_access(p_space, true) then raise exception 'Sem permissão para alterar este espaço.' using errcode = '42501'; end if;
  insert into private.space_marketing_consent (establishment_id, granted, updated_by, updated_at)
  values (p_space, coalesce(p_granted, false), auth.uid(), now())
  on conflict (establishment_id) do update set granted = excluded.granted, updated_by = excluded.updated_by, updated_at = excluded.updated_at;
  perform private.audit(case when p_granted then 'marketing.granted' else 'marketing.revoked' end, p_space, p_space);
end;
$$;
create function public.set_space_marketing_consent(p_space uuid, p_granted boolean) returns void
language sql security invoker set search_path = '' as $$ select private.set_space_marketing_consent(p_space, p_granted) $$;

revoke all on function
  private.my_legal_status(), private.accept_legal_terms(text),
  private.create_space_with_terms(text, text, text, text, text, boolean),
  private.space_marketing_consent(uuid), private.set_space_marketing_consent(uuid, boolean),
  public.my_legal_status(), public.accept_legal_terms(text),
  public.create_space(text, text, text, text, text, boolean),
  public.space_marketing_consent(uuid), public.set_space_marketing_consent(uuid, boolean)
from public, anon, authenticated;
grant execute on function
  private.my_legal_status(), private.accept_legal_terms(text),
  private.create_space_with_terms(text, text, text, text, text, boolean),
  private.space_marketing_consent(uuid), private.set_space_marketing_consent(uuid, boolean),
  public.my_legal_status(), public.accept_legal_terms(text),
  public.create_space(text, text, text, text, text, boolean),
  public.space_marketing_consent(uuid), public.set_space_marketing_consent(uuid, boolean)
to authenticated;
-- private.create_space continua executável apenas como etapa interna de create_space_with_terms.
revoke execute on function private.create_space(text, text, text, text) from authenticated;
