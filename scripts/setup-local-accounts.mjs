import { createClient } from '@supabase/supabase-js';
import { randomBytes } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readFile, writeFile, mkdir } from 'node:fs/promises';

const env = Object.fromEntries(
  (await readFile('.env.local', 'utf8'))
    .split(/\r?\n/)
    .filter((line) => line.includes('='))
    .map((line) => {
      const index = line.indexOf('=');
      return [line.slice(0, index), line.slice(index + 1)];
    }),
);
if (!['127.0.0.1', 'localhost'].includes(new URL(env.VITE_SUPABASE_URL).hostname))
  throw new Error('Contas de teste somente no ambiente local.');
await mkdir('.tools', { recursive: true });
let accounts;
try {
  accounts = JSON.parse(await readFile('.tools/accounts.local.json', 'utf8'));
} catch (error) {
  if (error.code !== 'ENOENT') throw error;
  accounts = [
    {
      role: 'Administração Zelupia',
      email: 'administracao@zelupia.local',
      password: `Z!${randomBytes(18).toString('base64url')}`,
      name: 'Administração Zelupia',
    },
    {
      role: 'Responsável pelo espaço',
      email: 'espaco@zelupia.local',
      password: `Z!${randomBytes(18).toString('base64url')}`,
      name: 'Responsável Exemplo',
    },
    {
      role: 'Cliente',
      email: 'cliente@zelupia.local',
      password: `Z!${randomBytes(18).toString('base64url')}`,
      name: 'Cliente Exemplo',
    },
  ];
  await writeFile('.tools/accounts.local.json', JSON.stringify(accounts, null, 2));
}
const sql = (query) =>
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
for (const account of accounts) {
  const client = createClient(env.VITE_SUPABASE_URL, env.VITE_SUPABASE_PUBLISHABLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  let result = await client.auth.signInWithPassword({ email: account.email, password: account.password });
  if (result.error) {
    result = await client.auth.signUp({
      email: account.email,
      password: account.password,
      options: { data: { display_name: account.name } },
    });
  }
  if (result.error || !result.data.user)
    throw new Error(`Não foi possível preparar ${account.role}. Nenhuma conta existente teve sua senha alterada.`);
  const id = result.data.user.id;
  if (!/^[0-9a-f-]{36}$/.test(id)) throw new Error('UUID inválido');
  const profile = await client.from('profiles').select('id').eq('id', id).maybeSingle();
  if (profile.error) throw new Error(profile.error.message);
  if (!profile.data) {
    const created = await client.from('profiles').insert({ id, display_name: account.name });
    if (created.error) throw new Error(created.error.message);
  }
  if (account.email === 'administracao@zelupia.local')
    sql(`insert into private.platform_admins(user_id) values('${id}'::uuid) on conflict do nothing;`);
  if (account.email === 'espaco@zelupia.local')
    sql(
      `insert into public.establishment_members(establishment_id,user_id,permission) values('10000000-0000-4000-8000-000000000001','${id}'::uuid,'owner') on conflict do nothing;`,
    );
  await client.auth.signOut({ scope: 'local' });
}
await writeFile(
  '.tools/acessos.local.txt',
  `ZELUPIA — ACESSOS EXCLUSIVOS DE DESENVOLVIMENTO LOCAL\n\nNunca usar estas contas/senhas em produção. Não compartilhar nem versionar este arquivo.\n\n${accounts.map((account) => `${account.role}\nE-mail: ${account.email}\nSenha: ${account.password}\nPágina: http://127.0.0.1:5173/${account.email.startsWith('administracao') ? 'admin' : account.email.startsWith('espaco') ? 'painel' : 'perfil'}\n`).join('\n')}`,
);
console.log(
  'Três acessos locais preparados. E-mails e senhas estão somente em .tools/acessos.local.txt (ignorado pelo Git).',
);
