-- Foto de perfil dos profissionais.
-- Arquivo WebP pequeno (400×400, recortado e comprimido no navegador) no bucket space-images,
-- em <establishment_id>/professional-<uuid>.webp. O banco guarda só o caminho.

alter table public.professionals
  add column photo_path text,
  add constraint professionals_photo_path_check check (
    photo_path is null or (
      photo_path ~ '^[0-9a-f-]{36}/professional-[0-9a-f-]{36}\.webp$'
      and split_part(photo_path, '/', 1) = establishment_id::text
    )
  );
comment on column public.professionals.photo_path is 'Foto de perfil no bucket space-images (WebP 400×400).';

-- Envio permitido também para fotos de profissionais (somente WebP).
drop policy space_images_insert on storage.objects;
create policy space_images_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'space-images'
  and (
    name ~ '^[0-9a-f-]{36}/(cover|logo)-[0-9a-f-]{36}\.(webp|jpg|png)$'
    or name ~ '^[0-9a-f-]{36}/professional-[0-9a-f-]{36}\.webp$'
  )
  and private.can_access((storage.foldername(name))[1]::uuid, true)
);

-- Define ou remove (p_path nulo) a foto. Devolve o caminho anterior para o app apagar o arquivo antigo.
create function private.set_professional_photo(p_professional uuid, p_path text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_space uuid; v_old text;
begin
  select establishment_id, photo_path into v_space, v_old from public.professionals where id = p_professional for update;
  if v_space is null then raise exception 'Profissional não encontrado.' using errcode = '22023'; end if;
  if not private.can_access(v_space, true) then raise exception 'Sem permissão para alterar este profissional.' using errcode = '42501'; end if;
  if p_path is not null then
    if p_path !~ ('^' || v_space::text || '/professional-[0-9a-f-]{36}\.webp$') then
      raise exception 'Arquivo não pertence a este espaço.' using errcode = '22023';
    end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'space-images' and o.name = p_path) then
      raise exception 'Envie a imagem antes de salvá-la.' using errcode = '22023';
    end if;
  end if;
  update public.professionals set photo_path = p_path where id = p_professional;
  perform private.audit('professional.photo', p_professional, v_space);
  return case when v_old is distinct from p_path then v_old end;
end;
$$;
create function public.set_professional_photo(p_professional uuid, p_path text) returns text
language sql security invoker set search_path = '' as $$ select private.set_professional_photo(p_professional, p_path) $$;

revoke all on function private.set_professional_photo(uuid, text), public.set_professional_photo(uuid, text) from public, anon, authenticated;
grant execute on function private.set_professional_photo(uuid, text), public.set_professional_photo(uuid, text) to authenticated;
