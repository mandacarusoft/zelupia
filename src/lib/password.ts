/** Regra de senha forte (a mesma do Supabase Auth e do banco). */
export const PASSWORD_PATTERN = '(?=.*[a-z])(?=.*[A-Z])(?=.*\\d).{10,}';
export const PASSWORD_MESSAGE = 'Use pelo menos 10 caracteres, com letra maiúscula, letra minúscula e número.';

export function isStrongPassword(value: string) {
  return new RegExp(`^${PASSWORD_PATTERN}$`).test(value);
}
