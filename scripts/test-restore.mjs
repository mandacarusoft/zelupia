import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { dockerExecSync, localDatabaseContainer } from './lib/local-docker.mjs';

// A origem é sempre um contêiner local, e o destino é um banco novo criado pela própria suíte.
const database = `zelupia_restore_${randomBytes(6).toString('hex')}`;
const sql = (query, target = 'postgres') =>
  dockerExecSync(
    [
      'exec',
      '-i',
      localDatabaseContainer,
      'psql',
      '-X',
      '-U',
      'postgres',
      '-d',
      target,
      '-v',
      'ON_ERROR_STOP=1',
      '-Atq',
    ],
    { input: query, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] },
  );
let created = false;
try {
  const backup = dockerExecSync(
    ['exec', localDatabaseContainer, 'pg_dump', '-U', 'postgres', '-d', 'postgres', '-Fc'],
    { maxBuffer: 128 * 1024 * 1024, stdio: ['pipe', 'pipe', 'pipe'] },
  );
  sql(`create database ${database};`);
  created = true;
  dockerExecSync(
    [
      'exec',
      '-i',
      localDatabaseContainer,
      'pg_restore',
      '-U',
      'supabase_admin',
      '-d',
      database,
      '--single-transaction',
      '--exit-on-error',
    ],
    { input: backup, stdio: ['pipe', 'pipe', 'pipe'], maxBuffer: 128 * 1024 * 1024 },
  );
  const check =
    "select to_regclass('private.legal_acceptances') is not null and to_regprocedure('private.is_admin()') is not null and (select count(*) > 0 from public.categories);";
  assert.equal(sql(check, database).trim(), 't');
  assert.equal(
    sql('select count(*) from supabase_migrations.schema_migrations;', database),
    sql('select count(*) from supabase_migrations.schema_migrations;'),
  );
  console.log(
    'Backup lógico completo restaurado em banco descartável: schema, dados e histórico de migrations verificados. Arquivos do Storage não integram o dump PostgreSQL.',
  );
} finally {
  if (created) sql(`drop database ${database};`);
}
