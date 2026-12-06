-- Fotos enviadas pelo iPhone/iPad.
-- Os navegadores do iPhone (Safari e todos os outros, que usam o motor do Safari) não gravam
-- imagens em WebP: o app converte para JPEG nesses aparelhos. Foto de perfil e foto do
-- profissional passam a aceitar .jpg, além de .webp. Capa e logo do espaço já aceitavam.

-- Foto de perfil da conta.
update storage.buckets set allowed_mime_types = array['image/webp', 'image/jpeg'] where id = 'avatars';

drop policy avatars_insert on storage.objects;
create policy avatars_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'avatars'
  and name ~ '^[0-9a-f-]{36}/avatar-[0-9a-f-]{36}\.(webp|jpg)$'
  and split_part(name, '/', 1) = auth.uid()::text
);

alter table public.profiles drop constraint profiles_avatar_path_check;
alter table public.profiles add constraint profiles_avatar_path_check check (
  avatar_path is null or (avatar_path ~ '^[0-9a-f-]{36}/avatar-[0-9a-f-]{36}\.(webp|jpg)$' and split_part(avatar_path, '/', 1) = id::text)
);

create or replace function private.set_my_avatar(p_path text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_old text;
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.' using errcode = '42501'; end if;
  if p_path is not null then
    if p_path !~ ('^' || auth.uid()::text || '/avatar-[0-9a-f-]{36}\.(webp|jpg)$') then
      raise exception 'Arquivo inválido.' using errcode = '22023';
    end if;
    if not exists (select 1 from storage.objects where bucket_id = 'avatars' and name = p_path) then
      raise exception 'Envie a imagem antes de salvá-la.' using errcode = '22023';
    end if;
  end if;
  select avatar_path into v_old from public.profiles where id = auth.uid() for update;
  update public.profiles set avatar_path = p_path where id = auth.uid();
  return case when v_old is distinct from p_path then v_old end;
end;
$$;

-- Foto do profissional (bucket space-images, que já aceita JPEG).
alter table public.professionals drop constraint professionals_photo_path_check;
alter table public.professionals add constraint professionals_photo_path_check check (
  photo_path is null or (
    photo_path ~ '^[0-9a-f-]{36}/professional-[0-9a-f-]{36}\.(webp|jpg)$'
    and split_part(photo_path, '/', 1) = establishment_id::text
  )
);

drop policy space_images_insert on storage.objects;
create policy space_images_insert on storage.objects for insert to authenticated
with check (
  bucket_id = 'space-images'
  and (
    name ~ '^[0-9a-f-]{36}/(cover|logo)-[0-9a-f-]{36}\.(webp|jpg|png)$'
    or name ~ '^[0-9a-f-]{36}/professional-[0-9a-f-]{36}\.(webp|jpg)$'
  )
  and private.can_access((storage.foldername(name))[1]::uuid, true)
);

create or replace function private.set_professional_photo(p_professional uuid, p_path text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_space uuid; v_old text;
begin
  select establishment_id, photo_path into v_space, v_old from public.professionals where id = p_professional for update;
  if v_space is null then raise exception 'Profissional não encontrado.' using errcode = '22023'; end if;
  if not private.can_access(v_space, true) then raise exception 'Sem permissão para alterar este profissional.' using errcode = '42501'; end if;
  if p_path is not null then
    if p_path !~ ('^' || v_space::text || '/professional-[0-9a-f-]{36}\.(webp|jpg)$') then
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
