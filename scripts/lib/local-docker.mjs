import { execFileSync } from 'node:child_process';

// Sem URL ou conexão remota: todos os comandos operam no Docker desta máquina.
export const localDatabaseContainer = process.env.LOCAL_DB_CONTAINER || 'supabase_db_zelupia';
if (!/^supabase_db_[a-zA-Z0-9_-]+$/.test(localDatabaseContainer)) throw new Error('Contêiner local inválido.');

export function dockerExecSync(args, options = {}) {
  const windows = process.platform === 'win32';
  return execFileSync(
    windows ? 'wsl' : 'docker',
    windows ? ['-d', 'Ubuntu-24.04', '--', 'docker', ...args] : args,
    options,
  );
}
