create function public.catalog_cities() returns table(city text,state_code text)
language sql stable security invoker set search_path='' as $$
 select distinct e.city,e.state_code from public.establishments e where e.published and e.review_status='approved' order by e.city,e.state_code limit 100;
$$;
revoke all on function public.catalog_cities() from public;
grant execute on function public.catalog_cities() to anon,authenticated;
