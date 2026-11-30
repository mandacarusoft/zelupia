import { describe, expect, it } from 'vitest';
import { friendlyError } from './errors';

describe('Mensagens de erro amigáveis', () => {
  it('traduz falhas conhecidas do Supabase', () => {
    expect(friendlyError({ message: 'Invalid login credentials' })).toBe('E-mail ou senha incorretos.');
    expect(friendlyError(new TypeError('Failed to fetch'))).toMatch(/conectar ao serviço/);
    expect(friendlyError({ message: 'conflicting key value violates exclusion constraint' })).toMatch(/sobrepõe/);
    expect(friendlyError({ message: 'duplicate key value violates unique constraint' })).toBe(
      'Esse registro já existe.',
    );
  });

  it('mantém mensagens próprias das RPCs', () => {
    expect(friendlyError({ message: 'O preço ou a duração mudou.' })).toBe('O preço ou a duração mudou.');
  });

  it('tem mensagem padrão para erros sem texto', () => {
    expect(friendlyError(null)).toBe('Não foi possível concluir. Tente novamente.');
  });
});

describe('banco desatualizado', () => {
  it('orienta procurar suporte sem expor comandos internos', () => {
    expect(friendlyError({ message: 'Could not find the function public.x(p) in the schema cache' })).toContain(
      'suporte',
    );
  });
});
