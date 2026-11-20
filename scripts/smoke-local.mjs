import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { createClient } from '@supabase/supabase-js';

const env = Object.fromEntries(
  (await readFile('.env.local', 'utf8'))
    .split(/\r?\n/)
    .filter((line) => line.includes('='))
    .map((line) => {
      const index = line.indexOf('=');
      return [line.slice(0, index), line.slice(index + 1)];
    }),
);
const url = env.VITE_SUPABASE_URL;
assert.ok(['127.0.0.1', 'localhost'].includes(new URL(url).hostname), 'Recusar teste em banco remoto');
const makeClient = () =>
  createClient(url, env.VITE_SUPABASE_PUBLISHABLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  });
const anon = makeClient();
const createdUsers = [];
try {
  const catalog = await anon.rpc('search_catalog', { p_city: 'Ipaumirim' });
  assert.equal(catalog.error, null);
  // Pelo menos os 4 exemplos do seed; espaços criados nos testes manuais também aparecem.
  assert.ok(catalog.data.length >= 4, `Catálogo com ${catalog.data.length} espaços`);
  const search = await anon.rpc('search_catalog', { p_city: 'Ipaumirim', p_query: 'essencia' });
  assert.equal(search.data?.[0]?.slug, 'espaco-essencia');
  const hidden = await anon.from('profiles').select('id').limit(1);
  assert.equal(hidden.error?.code, '42501');
  console.log('API pública: catálogo PostgreSQL, busca com acentos e bloqueio de perfis verificados.');

  const clients = [makeClient(), makeClient()];
  for (const client of clients) {
    const email = `zelupia-smoke-${randomUUID()}@example.test`;
    const password = `Z!${randomBytes(24).toString('hex')}`;
    const signup = await client.auth.signUp({ email, password });
    assert.equal(signup.error, null);
    assert.ok(signup.data.session, 'Supabase Auth deve emitir sessão local real');
    const id = signup.data.user.id;
    createdUsers.push(id);
    const profile = await client
      .from('profiles')
      .update({ display_name: 'Pessoa fictícia de teste' })
      .eq('id', id)
      .select('id')
      .single(); // perfil criado pelo trigger
    assert.equal(profile.error, null);
  }
  const [alpha, beta] = clients;
  const own = await alpha.from('profiles').select('id');
  assert.deepEqual(
    own.data?.map((row) => row.id),
    [createdUsers[0]],
  );
  const cross = await beta.from('profiles').select('id').eq('id', createdUsers[0]);
  assert.deepEqual(cross.data, []);
  const update = await beta.from('profiles').update({ display_name: 'Ataque' }).eq('id', createdUsers[0]).select('id');
  assert.deepEqual(update.data, []);
  const escalation = await alpha.from('establishment_members').insert({
    user_id: createdUsers[0],
    establishment_id: '10000000-0000-4000-8000-000000000001',
    permission: 'owner',
  });
  assert.equal(escalation.error?.code, '42501');
  const bypass = await alpha.from('calendar_entries').insert({
    establishment_id: '10000000-0000-4000-8000-000000000001',
    professional_id: '20000000-0000-4000-8000-000000000001',
    kind: 'block',
    starts_at: '2030-01-01T12:00:00Z',
    ends_at: '2030-01-01T13:00:00Z',
  });
  assert.equal(bypass.error?.code, '42501');
  for (const client of clients) assert.equal((await client.auth.signOut()).error, null);
  console.log(
    'Auth real: cadastro, sessão, saída, perfil próprio, isolamento entre contas e bloqueio de autoelevação/escrita direta verificados.',
  );
} finally {
  // Remover exclusivamente identidades descartáveis criadas por esta execução.
  // Não usamos privilégios administrativos em nenhuma asserção de RLS.
  if (createdUsers.length) {
    assert.ok(createdUsers.every((id) => /^[0-9a-f-]{36}$/.test(id)));
    const sql = `delete from auth.users where id in (${createdUsers.map((id) => `'${id}'::uuid`).join(',')}) and email like 'zelupia-smoke-%@example.test';`;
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
      { input: sql, stdio: ['pipe', 'pipe', 'pipe'] },
    );
    console.log('Identidades de teste removidas; dados do catálogo preservados.');
  }
}
