-- Expediente do dia em uma única operação: entrada, intervalo opcional e saída.
-- Substitui os períodos já cadastrados naquele dia da semana para o profissional,
-- gravando 1 período (sem intervalo) ou 2 períodos (antes e depois do intervalo).
-- Tudo na mesma transação: ou o dia inteiro é salvo, ou nada muda.
-- Os horários livres mostrados aos clientes (available_slots) já usam esses períodos,
-- então o intervalo deixa automaticamente de oferecer horários.
-- Alterar o expediente não cancela reservas já confirmadas.
create function private.save_day_hours(
  p_professional uuid,
  p_weekday integer,
  p_start integer,
  p_break_start integer,
  p_break_end integer,
  p_end integer
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_space uuid;
begin
  select establishment_id into v_space from public.professionals where id = p_professional for update;
  if v_space is null or not private.can_access(v_space, true) then
    raise exception 'Sem permissão para alterar horários.' using errcode = '42501';
  end if;
  if p_weekday is null or p_weekday not between 0 and 6 then
    raise exception 'Dia da semana inválido.' using errcode = '22023';
  end if;
  if p_start is null or p_end is null or p_start < 0 or p_end > 1440 or p_start >= p_end then
    raise exception 'A saída precisa ser depois da entrada.' using errcode = '22023';
  end if;
  if (p_break_start is null) <> (p_break_end is null) then
    raise exception 'Informe a saída e o retorno do intervalo, ou deixe os dois em branco.' using errcode = '22023';
  end if;
  if p_break_start is not null and not (p_start < p_break_start and p_break_start < p_break_end and p_break_end < p_end) then
    raise exception 'O intervalo precisa ficar entre a entrada e a saída, com o retorno depois da saída para o intervalo.' using errcode = '22023';
  end if;

  delete from public.weekly_availability where professional_id = p_professional and weekday = p_weekday;
  if p_break_start is null then
    insert into public.weekly_availability(establishment_id, professional_id, weekday, start_minute, end_minute)
    values (v_space, p_professional, p_weekday, p_start, p_end);
  else
    insert into public.weekly_availability(establishment_id, professional_id, weekday, start_minute, end_minute)
    values (v_space, p_professional, p_weekday, p_start, p_break_start),
           (v_space, p_professional, p_weekday, p_break_end, p_end);
  end if;
  perform private.audit('hours.updated', p_professional, v_space);
end;
$$;

create function public.save_day_hours(
  p_professional uuid,
  p_weekday integer,
  p_start integer,
  p_break_start integer,
  p_break_end integer,
  p_end integer
) returns void
language sql security invoker set search_path = '' as $$
  select private.save_day_hours(p_professional, p_weekday, p_start, p_break_start, p_break_end, p_end);
$$;

revoke all on function private.save_day_hours(uuid, integer, integer, integer, integer, integer) from public, anon, authenticated;
revoke all on function public.save_day_hours(uuid, integer, integer, integer, integer, integer) from public, anon, authenticated;
grant execute on function private.save_day_hours(uuid, integer, integer, integer, integer, integer) to authenticated;
grant execute on function public.save_day_hours(uuid, integer, integer, integer, integer, integer) to authenticated;
