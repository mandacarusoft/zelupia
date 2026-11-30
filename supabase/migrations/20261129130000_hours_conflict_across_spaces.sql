-- Uma mesma pessoa pode trabalhar em vários espaços (um profissional por espaço,
-- ligados à mesma conta em private.professional_accounts). O expediente de um
-- espaço não pode coincidir com o de outro: a pessoa não está em dois lugares ao mesmo tempo.
-- A regra vale ao salvar horários, ao ligar a conta a um novo espaço e ao reativar o profissional.
-- Profissionais inativos não contam (não recebem reservas).

create function private.weekday_label(p_weekday integer)
returns text language sql immutable set search_path = '' as $$
  select (array['domingo','segunda-feira','terça-feira','quarta-feira','quinta-feira','sexta-feira','sábado'])[p_weekday + 1];
$$;

create function private.minute_label(p_minute integer)
returns text language sql immutable set search_path = '' as $$
  select lpad((p_minute / 60)::text, 2, '0') || ':' || lpad((p_minute % 60)::text, 2, '0');
$$;

-- Confere todo o expediente do profissional contra os outros vínculos da mesma conta.
create function private.assert_no_hours_conflict(p_professional uuid)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid;
  v_conflict record;
begin
  select user_id into v_user from private.professional_accounts where professional_id = p_professional;
  if v_user is null then
    return;
  end if;
  if not coalesce((select active from public.professionals where id = p_professional), false) then
    return;
  end if;
  -- Serializa alterações da mesma pessoa feitas ao mesmo tempo em espaços diferentes.
  perform pg_advisory_xact_lock(hashtextextended('hours:' || v_user::text, 0));

  select e.name, w.weekday, w.start_minute, w.end_minute
    into v_conflict
  from public.weekly_availability mine
  join private.professional_accounts pa on pa.user_id = v_user and pa.professional_id <> p_professional
  join public.professionals p on p.id = pa.professional_id and p.active
  join public.weekly_availability w on w.professional_id = pa.professional_id
    and w.weekday = mine.weekday
    and w.start_minute < mine.end_minute
    and mine.start_minute < w.end_minute
  join public.establishments e on e.id = w.establishment_id
  where mine.professional_id = p_professional
  order by w.weekday, w.start_minute
  limit 1;

  if found then
    raise exception 'Conflito de horário: esta pessoa já tem expediente em "%" na % das % às %. Escolha outro horário.',
      v_conflict.name, private.weekday_label(v_conflict.weekday),
      private.minute_label(v_conflict.start_minute), private.minute_label(v_conflict.end_minute)
      using errcode = 'P0001';
  end if;
end;
$$;

create function private.check_hours_on_availability()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_no_hours_conflict(new.professional_id);
  return null;
end;
$$;

create function private.check_hours_on_account()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_no_hours_conflict(new.professional_id);
  return null;
end;
$$;

create function private.check_hours_on_reactivation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_no_hours_conflict(new.id);
  return null;
end;
$$;

revoke all on function private.weekday_label(integer), private.minute_label(integer),
  private.assert_no_hours_conflict(uuid), private.check_hours_on_availability(),
  private.check_hours_on_account(), private.check_hours_on_reactivation()
  from public, anon, authenticated;

create trigger weekly_availability_no_conflict
after insert or update on public.weekly_availability
for each row execute function private.check_hours_on_availability();

create trigger professional_accounts_no_conflict
after insert or update of user_id, professional_id on private.professional_accounts
for each row execute function private.check_hours_on_account();

create trigger professionals_reactivation_no_conflict
after update of active on public.professionals
for each row when (new.active and not old.active)
execute function private.check_hours_on_reactivation();
