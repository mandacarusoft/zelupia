import test from 'node:test';
import assert from 'node:assert/strict';
import { productionErrors } from '../check-production.mjs';

const valid = {
  VITE_SITE_URL: 'https://zelupia.com.br',
  VITE_SUPABASE_URL: 'https://projetoteste.supabase.co',
  VITE_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_fixture',
  VITE_LEGAL_NAME: 'Empresa Teste',
  VITE_LEGAL_DOCUMENT: '00.000.000/0001-00',
  VITE_LEGAL_ADDRESS: 'Rua de Teste, 123',
  VITE_LEGAL_CONTACT_EMAIL: 'contato@zelupia.com.br',
  VITE_LEGAL_DPO_NAME: 'Contato de Privacidade',
  VITE_LEGAL_DPO_EMAIL: 'privacidade@zelupia.com.br',
  VITE_LEGAL_FORUM_CITY: 'Ipaumirim/CE',
};
test('configuração pública HTTPS e completa permite build', () => {
  assert.deepEqual(productionErrors(valid), []);
});
test('ambiente local, segredo e documento incompleto bloqueiam produção', () => {
  const errors = productionErrors({
    ...valid,
    VITE_SUPABASE_URL: 'http://127.0.0.1:54321',
    VITE_SUPABASE_PUBLISHABLE_KEY: 'sb_secret_confidencial',
    VITE_LEGAL_DOCUMENT: '[CNPJ]',
  });
  assert.equal(errors.length, 4);
  assert.ok(errors.every((message) => !message.includes('confidencial')));
});
test('service_role em qualquer variável pública é recusado sem imprimir token', () => {
  const token = `eyJhbGciOiJIUzI1NiJ9.${Buffer.from(JSON.stringify({ role: 'service_role' })).toString('base64url')}.fixture`;
  const errors = productionErrors({ ...valid, VITE_OUTRA_CHAVE: token });
  assert.equal(errors.length, 1);
  assert.ok(!errors[0].includes(token));
});
test('chave anon legada continua aceita', () => {
  const token = `eyJhbGciOiJIUzI1NiJ9.${Buffer.from(JSON.stringify({ role: 'anon' })).toString('base64url')}.fixture`;
  assert.deepEqual(productionErrors({ ...valid, VITE_SUPABASE_PUBLISHABLE_KEY: token }), []);
});
test('origem Supabase fora da CSP e URL com credenciais são recusadas', () => {
  assert.ok(productionErrors({ ...valid, VITE_SUPABASE_URL: 'https://api.outrodominio.com' }).length);
  assert.ok(productionErrors({ ...valid, VITE_SITE_URL: 'https://usuario:senha@zelupia.com.br' }).length);
});
