import { spawnSync } from 'node:child_process';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { resolve } from 'node:path';
import { dockerExecSync, localDatabaseContainer } from './lib/local-docker.mjs';

const action = process.argv[2];
const workdir = resolve(process.env.LOCAL_SUPABASE_WORKDIR || '.');
const cli = resolve('node_modules/supabase/dist/supabase.js');
const network = 'zelupia-local';
const common = ['--workdir', workdir];
function run(args, capture = false) {
  const result = spawnSync(process.execPath, [cli, ...args, ...common], {
    encoding: 'utf8',
    maxBuffer: 128 * 1024 * 1024,
    stdio: capture ? ['ignore', 'pipe', 'pipe'] : 'inherit',
  });
  if (result.error) throw result.error;
  if (result.status !== 0) {
    // status/start podem conter chaves: não repassar a saída capturada.
    const detail = String(result.stderr || '').replace(/sb_(secret|publishable)_[\w-]+|eyJ[\w.-]{40,}/g, '[oculto]');
    throw new Error(`Supabase ${args[0]} falhou. ${detail}`);
  }
  return result.stdout;
}
if (process.platform === 'win32' && !['test', 'backup'].includes(action)) {
  const result = spawnSync(
    'powershell.exe',
    ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', 'scripts/local-supabase.ps1', action],
    { stdio: 'inherit' },
  );
  process.exit(result.status ?? 1);
}
switch (action) {
  case 'start': {
    try {
      dockerExecSync(['network', 'inspect', network], { stdio: 'ignore' });
    } catch {
      dockerExecSync(['network', 'create', '-o', 'com.docker.network.bridge.host_binding_ipv4=127.0.0.1', network], {
        stdio: 'ignore',
      });
    }
    run(['start', '--network-id', network], true);
    console.log('Supabase local iniciado; use npm run db:env para configurar a chave pública.');
    break;
  }
  case 'stop':
    run(['stop']);
    break;
  case 'status':
    console.log(
      dockerExecSync(
        [
          'ps',
          '--filter',
          `name=${localDatabaseContainer.replace('supabase_db_', '')}`,
          '--format',
          '{{.Names}}: {{.Status}} | {{.Ports}}',
        ],
        { encoding: 'utf8' },
      ),
    );
    break;
  case 'migrate':
    run(['migration', 'up']);
    break;
  case 'test': {
    const output = dockerExecSync(
      [
        'exec',
        '-i',
        localDatabaseContainer,
        'psql',
        '-X',
        '-q',
        '-At',
        '-U',
        'postgres',
        '-d',
        'postgres',
        '-v',
        'ON_ERROR_STOP=1',
      ],
      { input: readFileSync('supabase/tests/database.test.sql'), encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 },
    );
    const tap = output.split(/\r?\n/).filter((line) => /^(ok |not ok |#|1\.\.)/.test(line));
    console.log(tap.join('\n'));
    if (tap.some((line) => line.startsWith('not ok')) || !tap.some((line) => /^1\.\.\d+$/.test(line)))
      throw new Error('Testes SQL falharam ou não concluíram.');
    break;
  }
  case 'seed':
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
        'postgres',
        '-v',
        'ON_ERROR_STOP=1',
        '-1',
      ],
      { input: readFileSync('supabase/seed.sql'), stdio: ['pipe', 'inherit', 'inherit'] },
    );
    break;
  case 'types': {
    const types = run(['gen', 'types', '--schema', 'public'], true);
    if (!types.includes('export type Database')) throw new Error('Tipos não foram gerados.');
    writeFileSync('src/types/database.ts', types);
    break;
  }
  case 'env': {
    const status = JSON.parse(run(['status', '-o', 'json'], true));
    const url = status.API_URL || status.api_url;
    const key = status.PUBLISHABLE_KEY || status.publishable_key || status.ANON_KEY || status.anon_key;
    if (!key || !['127.0.0.1', 'localhost'].includes(new URL(url).hostname)) throw new Error('Status local inválido.');
    const destination = process.env.LOCAL_ENV_FILE || '.env.local';
    writeFileSync(destination, `VITE_SUPABASE_URL=${url}\nVITE_SUPABASE_PUBLISHABLE_KEY=${key}\n`);
    console.log(`${destination} configurado somente com URL e chave pública locais.`);
    break;
  }
  case 'backup': {
    mkdirSync('supabase/backups', { recursive: true });
    const name = `supabase/backups/local-${new Date().toISOString().replace(/[:.]/g, '-')}.dump`;
    const dump = dockerExecSync(
      ['exec', localDatabaseContainer, 'pg_dump', '-U', 'postgres', '-d', 'postgres', '-Fc'],
      { maxBuffer: 128 * 1024 * 1024 },
    );
    writeFileSync(name, dump, { mode: 0o600 });
    console.log(`Backup local protegido em ${name}. Objetos do Storage precisam de cópia separada.`);
    break;
  }
  default:
    throw new Error('Ação local inválida.');
}
