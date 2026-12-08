begin;

-- Link amigável do espaço: /espacos/<nome-do-espaco> no lugar de /espacos/espaco-<uuid>.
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

insert into supabase_migrations.schema_migrations (version, name)
values ('20261206000000', 'friendly_space_links')
on conflict (version) do nothing;

commit;
