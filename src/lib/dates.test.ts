import { describe, expect, it } from 'vitest';
import { addDays, displayTime, localDay, minuteLabel } from './dates';
describe('Datas do estabelecimento', () => {
  it('usa o dia e horário do espaço, mesmo após virar o dia em UTC', () => {
    expect(localDay(new Date('2026-11-17T01:00:00Z'), 'America/Fortaleza')).toBe('2026-11-16');
    expect(displayTime('2026-11-17T01:00:00Z', 'America/Fortaleza')).toBe('22:00');
  });
  it('avança e retrocede entre meses e considera ano bissexto', () => {
    expect(addDays('2028-02-28', 1)).toBe('2028-02-29');
    expect(addDays('2028-02-28', 2)).toBe('2028-03-01');
    expect(addDays('2027-01-01', -1)).toBe('2026-12-31');
  });
  it('apresenta períodos em minutos sem perder os limites de meia-noite', () => {
    expect(minuteLabel(540)).toBe('09:00');
    expect(minuteLabel(1440)).toBe('24:00');
  });
});
