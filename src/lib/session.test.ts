import { describe, expect, it } from 'vitest';
import { IDLE_LIMITS, idleRemaining, idleRole } from './session';

describe('sessão', () => {
  it('tempo de inatividade por perfil', () => {
    expect(idleRole([{ is_admin: true, permission: null }])).toBe('admin');
    expect(idleRole([{ is_admin: false, permission: 'owner' }])).toBe('team');
    expect(idleRole([{ is_admin: false, permission: 'staff' }])).toBe('team');
    expect(idleRole([{ is_admin: false, permission: null }])).toBe('customer');
    expect(IDLE_LIMITS.customer).toBe(30 * 60_000);
    expect(IDLE_LIMITS.team).toBe(2 * 60 * 60_000);
  });
  it('calcula o tempo restante', () => {
    const now = 10_000_000;
    expect(idleRemaining(now - 60_000, 'customer', now)).toBe(29 * 60_000);
    expect(idleRemaining(now - 31 * 60_000, 'customer', now)).toBeLessThan(0);
  });
});
