import { execFileSync } from 'node:child_process';
const email = process.argv[2]?.trim().toLowerCase();
if (!email || !/^[a-z0-9.!#$%&*+/=?^_`{|}~-]+@[a-z0-9.-]+$/.test(email))
  throw new Error('Uso: npm run admin:grant -- email-da-conta');
// O provisionamento é uma ação local confiável, nunca disponível no navegador.
const query = `do $grant$ declare v_id uuid; begin select id into v_id from auth.users where lower(email)='${email}'; if v_id is null then raise exception 'Crie primeiro sua conta pela interface da Zelupia.'; end if; insert into private.platform_admins(user_id) values(v_id) on conflict do nothing; end $grant$;`;
execFileSync(
  'wsl',
  [
    '-d',
    'Ubuntu-24.04',
    '--',
    'docker',
    'exec',
    '-i',
    'supabase_db_zelupia',
    'psql',
    '-U',
    'postgres',
    '-d',
    'postgres',
    '-v',
    'ON_ERROR_STOP=1',
    '-q',
  ],
  { input: query, stdio: ['pipe', 'pipe', 'pipe'] },
);
console.log('Acesso administrativo concedido à conta local informada. Entre novamente no app.');
