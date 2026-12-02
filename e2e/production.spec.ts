import { test, expect } from '@playwright/test';
import { randomBytes, randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { createClient } from '@supabase/supabase-js';
// @ts-expect-error Helper de infraestrutura Node em JavaScript, fora do bundle.
import { dockerExecSync, localDatabaseContainer } from '../scripts/lib/local-docker.mjs';

const env = Object.fromEntries(
  readFileSync(process.env.LOCAL_ENV_FILE || '.env.local', 'utf8')
    .split(/\r?\n/)
    .filter((line) => line.includes('='))
    .map((line) => {
      const i = line.indexOf('=');
      return [line.slice(0, i), line.slice(i + 1)];
    }),
);

test.afterEach(async ({ page }) => {
  // Evita credenciais descartáveis em snapshots automáticos de falha.
  await page.goto('about:blank');
});

test('login real, perfil privado e saída no celular', async ({ page }) => {
  const client = createClient(env.VITE_SUPABASE_URL, env.VITE_SUPABASE_PUBLISHABLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const email = `zelupia-e2e-${randomUUID()}@example.test`;
  const password = `Z!${randomBytes(20).toString('hex')}`;
  const { data, error } = await client.auth.signUp({
    email,
    password,
    options: { data: { display_name: 'Pessoa E2E' } },
  });
  expect(error).toBeNull();
  const id = data.user!.id;
  const errors: string[] = [];
  page.on('pageerror', (error) => errors.push(error.message));
  try {
    await page.goto('/entrar?voltar=%2Fperfil');
    await page.getByLabel('E-mail', { exact: true }).fill(email);
    await page.locator('input[name="password"]').fill(password);
    await page.getByRole('button', { name: 'Entrar na minha conta', exact: true }).click();
    await expect(page).toHaveURL(/\/perfil$/);
    await expect(page.getByRole('heading', { name: 'Olá, Pessoa.' })).toBeVisible();
    await page.reload();
    await expect(page.getByRole('heading', { name: 'Meus dados' })).toBeVisible();
    await page.getByRole('button', { name: 'Sair da minha conta', exact: true }).click();
    await page.goto('/perfil');
    await expect(page).toHaveURL(/\/entrar\?voltar=/);
    expect(errors).toEqual([]);
  } finally {
    await client.auth.signOut();
    expect(id).toMatch(/^[0-9a-f-]{36}$/);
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
        '-q',
      ],
      {
        input: `delete from auth.users where id='${id}'::uuid and email like 'zelupia-e2e-%@example.test';`,
        stdio: ['pipe', 'pipe', 'pipe'],
      },
    );
  }
});

test('rotas diretas, headers, cache e arquivos ausentes na prévia de produção', async ({ request }) => {
  for (const route of ['/', '/perfil', '/agendamentos', '/admin', '/espacos/qualquer-id']) {
    const response = await request.get(`http://127.0.0.1:4179${route}`);
    expect(response.status()).toBe(200);
    expect(await response.text()).toContain('<div id="root">');
    expect(response.headers()['x-content-type-options']).toBe('nosniff');
    expect(response.headers()['content-security-policy']).toContain("frame-ancestors 'none'");
    expect(response.headers()['cache-control']).toBe('no-store');
  }
  const index = await (await request.get('http://127.0.0.1:4179/')).text();
  const asset = index.match(/src="([^"]+\.js)"/)![1];
  const script = await request.get(`http://127.0.0.1:4179${asset}`);
  expect(script.headers()['content-type']).toContain('javascript');
  expect(script.headers()['cache-control']).toContain('immutable');
  for (const route of [
    '/api',
    '/api/inexistente',
    '/assets/inexistente.js',
    '/brand/inexistente.png',
    '/arquivo.json',
  ]) {
    expect((await request.get(`http://127.0.0.1:4179${route}`)).status()).toBe(404);
  }
});
