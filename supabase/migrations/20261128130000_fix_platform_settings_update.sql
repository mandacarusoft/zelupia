-- O Supabase recusa UPDATE sem WHERE (pg-safeupdate) em chamadas pela API.
-- platform_settings tem uma única linha (id = true); o WHERE deixa isso explícito.
create or replace function private.admin_save_platform_settings(
  p_trial_days integer, p_grace_days integer, p_plan_name text, p_price_cents integer, p_period_days integer,
  p_pix_key_type text, p_pix_key text, p_pix_holder text, p_pix_city text, p_instructions text, p_support text
) returns void language plpgsql security definer set search_path = '' as $$
declare v_key text := btrim(coalesce(p_pix_key, ''));
begin
  if not private.is_admin() then raise exception 'Acesso exclusivo da administração Zelupia.' using errcode = '42501'; end if;
  if v_key <> '' and (
    (p_pix_key_type = 'cpf' and v_key !~ '^\d{11}$') or
    (p_pix_key_type = 'cnpj' and v_key !~ '^\d{14}$') or
    (p_pix_key_type = 'phone' and v_key !~ '^\+55\d{10,11}$') or
    (p_pix_key_type = 'email' and v_key !~ '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$') or
    (p_pix_key_type = 'random' and v_key !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') or
    p_pix_key_type = ''
  ) then
    raise exception 'Chave PIX inválida para o tipo escolhido.' using errcode = '22023';
  end if;
  update private.platform_settings set
    trial_days = p_trial_days, grace_days = p_grace_days, plan_name = btrim(p_plan_name),
    plan_price_cents = p_price_cents, billing_period_days = p_period_days,
    pix_key_type = case when v_key = '' then '' else p_pix_key_type end, pix_key = v_key,
    pix_holder = btrim(coalesce(p_pix_holder, '')), pix_city = btrim(coalesce(p_pix_city, '')),
    payment_instructions = coalesce(p_instructions, ''), support_contact = btrim(coalesce(p_support, '')),
    updated_at = now(), updated_by = auth.uid()
  where id;
  perform private.audit('billing.settings', null, null);
end;
$$;
