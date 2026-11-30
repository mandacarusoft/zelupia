// Super Admin (dono da plataforma Zelupia) no banco LOCAL.
//
//   npm run superadmin -- definir voce@email.com [--senha "SuaSenha"] [--nome "Seu Nome"]
//   npm run superadmin -- listar
//   npm run superadmin -- remover voce@email.com
//   npm run superadmin                       (reaplica os e-mails salvos, ex.: depois de recriar o banco)
//
// "definir" cria a conta se ela ainda não existir (já confirmada) e concede o acesso total.
// O e-mail fica salvo em .tools/superadmin.local.json (ignorado pelo Git) para ser reaplicado.
// Roda só pelo terminal, direto no banco local: o navegador nunca consegue se promover.
import { execFileSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const STORE = '.tools/superadmin.local.json';
const EMAIL = /^[^\s@'"\\]+@[^\s@'"\\]+\.[^\s@'"\\]{2,}$/;

function fail(message) {
  console.error(`\n✖ ${message}\n`);
  process.exit(1);
}

/** Texto literal seguro para SQL (dollar-quoting com marcador aleatório). */
function lit(value) {
  const tag = `zl${randomBytes(6).toString('hex')}`;
  return `$${tag}$${value}$${tag}$`;
}

function sql(query) {
  if (process.env.SUPERADMIN_PRINT_SQL) {
    process.stdout.write(`${query}\n`);
    return '';
  }
  try {
    return execFileSync(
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
        '-At',
      ],
      { input: query, stdio: ['pipe', 'pipe', 'pipe'] },
    ).toString();
  } catch (error) {
    const detail = String(error.stderr || error.message)
      .replace(/^.*ERROR:\s*/s, '')
      .trim();
    fail(detail || 'Não foi possível falar com o banco local. Rode "npm run db:start" e tente de novo.');
  }
}

function loadStore() {
  if (!existsSync(STORE)) return [];
  try {
    return JSON.parse(readFileSync(STORE, 'utf8')).emails ?? [];
  } catch {
    return [];
  }
}
function saveStore(emails) {
  mkdirSync('.tools', { recursive: true });
  writeFileSync(STORE, JSON.stringify({ emails: [...new Set(emails)].sort() }, null, 2));
}

function option(args, name) {
  const index = args.indexOf(name);
  return index >= 0 ? args[index + 1] : undefined;
}

function createAccountSql(email, password, name) {
  return `
insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change,
  email_change_token_current, reauthentication_token, phone_change_token, phone_change)
select '00000000-0000-0000-0000-000000000000', gen_random_uuid(), 'authenticated', 'authenticated', ${lit(email)},
  extensions.crypt(${lit(password)}, extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  jsonb_build_object('display_name', ${lit(name)}), now(), now(), '', '', '', '', '', '', '', ''
where not exists (select 1 from auth.users where lower(email) = ${lit(email)});
insert into auth.identities (id, provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
select gen_random_uuid(), u.id::text, u.id,
  jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true, 'phone_verified', false),
  'email', null, now(), now()
from auth.users u
where lower(u.email) = ${lit(email)}
  and not exists (select 1 from auth.identities i where i.user_id = u.id and i.provider = 'email');`;
}

function grantSql(email) {
  return `
insert into private.platform_admins (user_id)
select id from auth.users where lower(email) = ${lit(email)}
on conflict do nothing;
select count(*) from private.platform_admins a join auth.users u on u.id = a.user_id where lower(u.email) = ${lit(email)};`;
}

const [command = 'aplicar', ...args] = process.argv.slice(2);

if (command === 'listar') {
  const rows =
    sql(`select u.email || ' · desde ' || to_char(a.created_at at time zone 'America/Fortaleza', 'DD/MM/YYYY')
    from private.platform_admins a join auth.users u on u.id = a.user_id order by u.email;`);
  const saved = loadStore();
  console.log('\nSuper Admins no banco local:');
  console.log(rows.trim() ? rows.trim().replace(/^/gm, '  • ') : '  (nenhum)');
  console.log(`\nSalvos para reaplicar: ${saved.length ? saved.join(', ') : '(nenhum)'}\n`);
} else if (command === 'definir') {
  const email = args[0]?.trim().toLowerCase();
  if (!email || !EMAIL.test(email))
    fail('Uso: npm run superadmin -- definir voce@email.com [--senha "..."] [--nome "..."]');
  let password = option(args, '--senha');
  const name = (option(args, '--nome') ?? 'Administração Zelupia').slice(0, 120);
  const exists = process.env.SUPERADMIN_PRINT_SQL
    ? false
    : sql(`select 1 from auth.users where lower(email) = ${lit(email)};`).trim() === '1';
  let generated = false;
  if (!exists) {
    if (!password) {
      password = `Z!${randomBytes(15).toString('base64url')}a7`;
      generated = true;
    }
    if (
      password.length < 10 ||
      password.length > 72 ||
      !/[a-z]/.test(password) ||
      !/[A-Z]/.test(password) ||
      !/\d/.test(password)
    )
      fail('A senha precisa ter de 10 a 72 caracteres, com letra maiúscula, letra minúscula e número.');
  }
  const granted = sql(`begin;${exists ? '' : createAccountSql(email, password, name)}${grantSql(email)}\ncommit;`);
  if (!process.env.SUPERADMIN_PRINT_SQL && granted.trim().split('\n').pop() !== '1')
    fail('Não foi possível conceder o acesso.');
  saveStore([...loadStore(), email]);
  console.log(`\n✔ ${email} agora é Super Admin da Zelupia (local).`);
  if (!exists) console.log('  Conta criada e já confirmada.');
  if (exists && password) console.log('  A conta já existia: a senha dela não foi alterada (--senha ignorado).');
  if (generated) console.log(`  Senha gerada (anote, não será mostrada de novo): ${password}`);
  console.log('  Entre em http://127.0.0.1:5173/admin (se já estava logado, saia e entre de novo).\n');
} else if (command === 'remover') {
  const email = args[0]?.trim().toLowerCase();
  if (!email || !EMAIL.test(email)) fail('Uso: npm run superadmin -- remover voce@email.com');
  sql(
    `delete from private.platform_admins where user_id in (select id from auth.users where lower(email) = ${lit(email)});`,
  );
  saveStore(loadStore().filter((item) => item !== email));
  console.log(`\n✔ ${email} não é mais Super Admin. A conta continua existindo.\n`);
} else if (command === 'aplicar') {
  const saved = loadStore();
  if (!saved.length) fail('Nenhum Super Admin salvo. Use: npm run superadmin -- definir voce@email.com');
  for (const email of saved) {
    const ok =
      sql(`begin;${grantSql(email)}\ncommit;`)
        .trim()
        .split('\n')
        .pop() === '1';
    console.log(
      ok ? `✔ ${email}` : `✖ ${email}: a conta não existe neste banco. Use "definir" com --senha para recriá-la.`,
    );
  }
} else {
  fail('Comandos: definir, listar, remover (ou sem comando para reaplicar os salvos).');
}
