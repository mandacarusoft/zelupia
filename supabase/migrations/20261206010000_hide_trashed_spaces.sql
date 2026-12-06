-- Espaço na lixeira some do catálogo para todo mundo.
-- O catálogo usa as regras de leitura da tabela; para quem está logado como Super Admin
-- (ou faz parte da equipe do espaço) essas regras liberam o espaço. Agora a busca e a
-- lista de cidades ignoram explicitamente os espaços da lixeira.

CREATE OR REPLACE FUNCTION public.search_catalog(p_city text, p_query text DEFAULT ''::text, p_category text DEFAULT ''::text, p_sort text DEFAULT 'name'::text, p_limit integer DEFAULT 12, p_offset integer DEFAULT 0)
 RETURNS TABLE(id uuid, slug text, name text, category_id text, city text, neighborhood text, description text, image_path text, cover_path text, logo_path text, is_demo boolean, price_cents integer, total_count bigint)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with matching as (
    select e.id, e.slug, e.name, e.category_id, e.city, e.neighborhood, e.description, e.image_path, e.cover_path, e.logo_path, e.is_demo,
      (select min(s.price_cents) from public.services s where s.establishment_id = e.id and s.active) as price_cents
    from public.establishments e
    where e.published and e.deleted_at is null and e.city = p_city
      and (coalesce(p_category, '') = '' or e.category_id = p_category or exists (select 1 from public.services s where s.establishment_id = e.id and s.category_id = p_category and s.active))
      and (btrim(coalesce(p_query, '')) = '' or position(extensions.unaccent(lower(btrim(left(p_query, 160)))) in extensions.unaccent(lower(e.name || ' ' || e.description || ' ' || e.neighborhood))) > 0
        or exists (select 1 from public.services s join public.categories c on c.id = s.category_id where s.establishment_id = e.id and s.active and position(extensions.unaccent(lower(btrim(left(p_query, 160)))) in extensions.unaccent(lower(s.name || ' ' || s.description || ' ' || c.name))) > 0))
  )
  select matching.*, count(*) over () as total_count from matching
  order by case when p_sort = 'price' then matching.price_cents end asc nulls last, matching.name, matching.id
  limit least(greatest(coalesce(p_limit, 12), 1), 24) offset least(greatest(coalesce(p_offset, 0), 0), 10000);
$function$;

CREATE OR REPLACE FUNCTION public.catalog_cities()
 RETURNS TABLE(city text, state_code text)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select distinct e.city,e.state_code from public.establishments e where e.published and e.deleted_at is null and e.review_status='approved' order by e.city,e.state_code limit 100;
$function$;
