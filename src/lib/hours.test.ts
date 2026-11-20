import { describe, expect, it } from 'vitest';
import { buildDayHours, parseTime } from './hours';

describe('Expediente com intervalo', () => {
  it('converte horário em minutos', () => {
    expect(parseTime('09:30')).toBe(570);
    expect(parseTime('')).toBeNull();
    expect(parseTime('25:00')).toBeNull();
  });

  it('aceita os quatro horários', () => {
    expect(buildDayHours('08:00', '12:00', '13:30', '18:00')).toEqual({
      hours: { start: 480, breakStart: 720, breakEnd: 810, end: 1080 },
    });
  });

  it('aceita o dia sem intervalo', () => {
    expect(buildDayHours('09:00', '', '', '18:00')).toEqual({
      hours: { start: 540, breakStart: null, breakEnd: null, end: 1080 },
    });
  });

  it('trata saída 00:00 como meia-noite', () => {
    expect(buildDayHours('18:00', '', '', '00:00')).toEqual({
      hours: { start: 1080, breakStart: null, breakEnd: null, end: 1440 },
    });
  });

  it('rejeita horários fora de ordem ou incompletos', () => {
    expect(buildDayHours('18:00', '', '', '09:00')).toHaveProperty('error');
    expect(buildDayHours('08:00', '12:00', '', '18:00')).toHaveProperty('error');
    expect(buildDayHours('08:00', '13:00', '12:00', '18:00')).toHaveProperty('error');
    expect(buildDayHours('08:00', '07:00', '09:00', '18:00')).toHaveProperty('error');
    expect(buildDayHours('08:00', '12:00', '19:00', '18:00')).toHaveProperty('error');
  });
});
