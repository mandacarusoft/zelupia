import { describe, expect, it } from 'vitest';
import { isStrongPassword } from './password';

describe('senha forte', () => {
  it('exige maiúscula, minúscula, número e 10 caracteres', () => {
    expect(isStrongPassword('SenhaForte1')).toBe(true);
    expect(isStrongPassword('senhafraca1')).toBe(false);
    expect(isStrongPassword('SENHAFRACA1')).toBe(false);
    expect(isStrongPassword('SenhaFraca')).toBe(false);
    expect(isStrongPassword('Curta1')).toBe(false);
  });
});
