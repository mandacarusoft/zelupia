// Expediente diário: entrada, intervalo opcional (saída e retorno) e saída.
// Os minutos são contados desde a meia-noite no fuso do estabelecimento.

export type DayHours = { start: number; breakStart: number | null; breakEnd: number | null; end: number };

/** "09:30" -> 570. Campo vazio -> null. */
export function parseTime(value: string): number | null {
  const match = /^(\d{1,2}):(\d{2})$/.exec(value.trim());
  if (!match) return null;
  const hour = Number(match[1]);
  const minute = Number(match[2]);
  if (hour > 23 || minute > 59) return null;
  return hour * 60 + minute;
}

/** Valida os 4 horários e devolve os minutos, ou a mensagem de erro para o formulário. */
export function buildDayHours(
  startText: string,
  breakStartText: string,
  breakEndText: string,
  endText: string,
): { hours: DayHours } | { error: string } {
  const start = parseTime(startText);
  // 00:00 na saída significa meia-noite do fim do dia.
  const endParsed = parseTime(endText);
  const end = endParsed === 0 ? 1440 : endParsed;
  if (start === null || end === null) return { error: 'Informe a entrada e a saída.' };
  if (start >= end) return { error: 'A saída precisa ser depois da entrada.' };

  const breakStart = breakStartText ? parseTime(breakStartText) : null;
  const breakEnd = breakEndText ? parseTime(breakEndText) : null;
  if ((breakStart === null) !== (breakEnd === null)) return { error: 'Informe a saída e o retorno do almoço.' };
  if (breakStart !== null && breakEnd !== null && !(start < breakStart && breakStart < breakEnd && breakEnd < end))
    return {
      error: 'O almoço precisa ficar entre a entrada e a saída, com o retorno depois da saída para o almoço.',
    };

  return { hours: { start, breakStart, breakEnd, end } };
}
