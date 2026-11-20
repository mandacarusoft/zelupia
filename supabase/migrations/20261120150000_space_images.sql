-- Fotos de capa e de perfil (logo) enviadas pelo próprio estabelecimento.
-- Arquivos no bucket público space-images, em <establishment_id>/<cover|logo>-<uuid>.<ext>.
-- Somente owner/manager do espaço (ou admin) enviam e removem arquivos da pasta do espaço.
-- A troca da imagem exibida passa pela RPC set_space_image, que valida dono, tipo e existência do arquivo.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('space-images', 'space-images', true, 5242880, array['image/webp', 'image/jpeg', 'image/png'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

create policy space_images_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'space-images'
  and name ~ '^[0-9a-f-]{36}/(cover|logo)-[0-9a-f-]{36}\.(webp|jpg|png)$'
  and private.can_access((storage.foldername(name))[1]::uuid, true)
);
create policy space_images_delete on storage.objects for delete to authenticated
using (
  bucket_id = 'space-images'
  and name ~ '^[0-9a-f-]{36}/'
  and private.can_access((storage.foldername(name))[1]::uuid, true)
);
-- Leitura pública pela URL do bucket; listagem pela API restrita a quem gerencia o espaço.
create policy space_images_select on storage.objects for select to authenticated
using (
  bucket_id = 'space-images'
  and name ~ '^[0-9a-f-]{36}/'
  and private.can_access((storage.foldername(name))[1]::uuid, false)
);

alter table public.establishments
  add column cover_path text,
  add column logo_path text,
  add constraint establishments_cover_path_check check (
    cover_path is null or (cover_path ~ '^[0-9a-f-]{36}/cover-[0-9a-f-]{36}\.(webp|jpg|png)$' and split_part(cover_path, '/', 1) = id::text)
  ),
  add constraint establishments_logo_path_check check (
    logo_path is null or (logo_path ~ '^[0-9a-f-]{36}/logo-[0-9a-f-]{36}\.(webp|jpg|png)$' and split_part(logo_path, '/', 1) = id::text)
  );
comment on column public.establishments.cover_path is 'Foto de capa no bucket space-images. Nula: usa image_path ilustrativa.';
comment on column public.establishments.logo_path is 'Foto de perfil/logo no bucket space-images.';

-- Define ou remove (p_path nulo) a capa ou o logo. Devolve o caminho anterior para o app apagar o arquivo antigo.
create function private.set_space_image(p_space uuid, p_kind text, p_path text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_old text;
begin
  if not private.can_access(p_space, true) then raise exception 'Sem permissão para alterar as fotos deste espaço.' using errcode = '42501'; end if;
  if p_kind not in ('cover', 'logo') then raise exception 'Tipo de imagem inválido.' using errcode = '22023'; end if;
  if p_path is not null then
    if split_part(p_path, '/', 1) <> p_space::text or split_part(split_part(p_path, '/', 2), '-', 1) <> p_kind then
      raise exception 'Arquivo não pertence a este espaço.' using errcode = '22023';
    end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'space-images' and o.name = p_path) then
      raise exception 'Envie a imagem antes de salvá-la.' using errcode = '22023';
    end if;
  end if;
  if p_kind = 'cover' then
    select cover_path into v_old from public.establishments where id = p_space for update;
    update public.establishments set cover_path = p_path where id = p_space;
  else
    select logo_path into v_old from public.establishments where id = p_space for update;
    update public.establishments set logo_path = p_path where id = p_space;
  end if;
  perform private.audit('space.image.' || p_kind, p_space, p_space);
  return v_old;
end;
$$;
create function public.set_space_image(p_space uuid, p_kind text, p_path text) returns text
language sql security invoker set search_path = '' as $$ select private.set_space_image(p_space, p_kind, p_path) $$;
revoke all on function private.set_space_image(uuid, text, text), public.set_space_image(uuid, text, text) from public, anon, authenticated;
grant execute on function private.set_space_image(uuid, text, text), public.set_space_image(uuid, text, text) to authenticated;

-- Catálogo passa a devolver capa e logo.
drop function public.search_catalog(text, text, text, text, integer, integer);
create function public.search_catalog(p_city text, p_query text default '', p_category text default '', p_sort text default 'name', p_limit integer default 12, p_offset integer default 0)
returns table (id uuid, slug text, name text, category_id text, city text, neighborhood text, description text, image_path text, cover_path text, logo_path text, is_demo boolean, price_cents integer, total_count bigint)
language sql stable security invoker set search_path = '' as $$
  with matching as (
    select e.id, e.slug, e.name, e.category_id, e.city, e.neighborhood, e.description, e.image_path, e.cover_path, e.logo_path, e.is_demo,
      (select min(s.price_cents) from public.services s where s.establishment_id = e.id and s.active) as price_cents
    from public.establishments e
    where e.published and e.city = p_city
      and (coalesce(p_category, '') = '' or e.category_id = p_category or exists (select 1 from public.services s where s.establishment_id = e.id and s.category_id = p_category and s.active))
      and (btrim(coalesce(p_query, '')) = '' or position(extensions.unaccent(lower(btrim(left(p_query, 160)))) in extensions.unaccent(lower(e.name || ' ' || e.description || ' ' || e.neighborhood))) > 0
        or exists (select 1 from public.services s join public.categories c on c.id = s.category_id where s.establishment_id = e.id and s.active and position(extensions.unaccent(lower(btrim(left(p_query, 160)))) in extensions.unaccent(lower(s.name || ' ' || s.description || ' ' || c.name))) > 0))
  )
  select matching.*, count(*) over () as total_count from matching
  order by case when p_sort = 'price' then matching.price_cents end asc nulls last, matching.name, matching.id
  limit least(greatest(coalesce(p_limit, 12), 1), 24) offset least(greatest(coalesce(p_offset, 0), 0), 10000);
$$;
revoke all on function public.search_catalog(text, text, text, text, integer, integer) from public;
grant execute on function public.search_catalog(text, text, text, text, integer, integer) to anon, authenticated;
