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
assert.equal(new URL(env.VITE_SUPABASE_URL).hostname, '127.0.0.1');
const client = createClient(env.VITE_SUPABASE_URL, env.VITE_SUPABASE_PUBLISHABLE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});
const email = `zelupia-recovery-${randomUUID()}@example.test`;
const password = `Z!${randomBytes(20).toString('hex')}`;
let userId;
let mailId;
try {
  const signup = await client.auth.signUp({ email, password });
  assert.equal(signup.error, null);
  userId = signup.data.user.id;
  await client.auth.signOut();
  const sent = await client.auth.resetPasswordForEmail(email, { redirectTo: 'http://127.0.0.1:5173/redefinir-senha' });
  assert.equal(sent.error, null);
  for (let attempt = 0; attempt < 20; attempt++) {
    const search = await (
      await fetch(`http://127.0.0.1:54324/api/v1/search?query=${encodeURIComponent(`to:${email}`)}`)
    ).json();
    mailId = search.messages?.[0]?.ID;
    if (mailId) break;
    await new Promise((resolve) => setTimeout(resolve, 250));
  }
  assert.ok(mailId, 'E-mail de recuperação capturado somente no Mailpit local');
  const mail = await (await fetch(`http://127.0.0.1:54324/api/v1/message/${mailId}`)).json();
  const links = [...mail.HTML.matchAll(/href="([^"]+)"/g)].map((match) => match[1].replaceAll('&amp;', '&'));
  const verify = links.find((value) => value.includes('/auth/v1/verify'));
  assert.ok(verify);
  assert.equal(new URL(verify).hostname, '127.0.0.1');
  const response = await fetch(verify, { redirect: 'manual' });
  const redirect = response.headers.get('location');
  assert.ok(redirect?.startsWith('http://127.0.0.1:5173/redefinir-senha#'));
  const session = new URLSearchParams(new URL(redirect).hash.slice(1));
  const recovered = await client.auth.setSession({
    access_token: session.get('access_token'),
    refresh_token: session.get('refresh_token'),
  });
  assert.equal(recovered.error, null);
  const nextPassword = `Y!${randomBytes(20).toString('hex')}`;
  const update = await client.auth.updateUser({ password: nextPassword });
  assert.equal(update.error, null);
  await client.auth.signOut();
  assert.ok((await client.auth.signInWithPassword({ email, password })).error);
  assert.equal((await client.auth.signInWithPassword({ email, password: nextPassword })).error, null);
  await client.auth.signOut();
  console.log(
    'Recuperação real: e-mail local, URL de retorno, sessão de recuperação, nova senha e novo login aprovados. Tokens não foram exibidos nem persistidos.',
  );
} finally {
  if (mailId) {
    assert.ok(typeof mailId === 'string' && mailId.length > 0);
    const response = await fetch('http://127.0.0.1:54324/api/v1/messages', {
      method: 'DELETE',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ IDs: [mailId] }),
    });
    assert.ok(response.ok);
  }
  if (userId) {
    assert.match(userId, /^[0-9a-f-]{36}$/);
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
      {
        input: `delete from auth.users where id='${userId}'::uuid and email like 'zelupia-recovery-%@example.test';`,
        stdio: ['pipe', 'pipe', 'pipe'],
      },
    );
  }
  console.log('Somente a conta e a mensagem descartáveis desta execução foram removidas.');
}
