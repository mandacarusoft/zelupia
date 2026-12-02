import assert from 'node:assert/strict';
import { totp } from './lib/totp.mjs';
import { randomBytes, randomUUID } from 'node:crypto';
import { dockerExecSync, localDatabaseContainer } from './lib/local-docker.mjs';
import { readFile } from 'node:fs/promises';
import { createClient } from '@supabase/supabase-js';

const env = Object.fromEntries(
  (await readFile(process.env.LOCAL_ENV_FILE || '.env.local', 'utf8'))
    .split(/\r?\n/)
    .filter((line) => line.includes('='))
    .map((line) => {
      const index = line.indexOf('=');
      return [line.slice(0, index), line.slice(index + 1)];
    }),
);
assert.ok(['127.0.0.1', 'localhost'].includes(new URL(env.VITE_SUPABASE_URL).hostname), 'Somente ambiente local');
const makeClient = () =>
  createClient(env.VITE_SUPABASE_URL, env.VITE_SUPABASE_PUBLISHABLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
const sql = (query) =>
  dockerExecSync(
    ['exec', '-i', localDatabaseContainer, 'psql', '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1', '-q'],
    { input: query, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] },
  );
const success = async (request, label) => {
  const response = await request;
  assert.equal(response.error, null, label ? `${label}: ${response.error?.message}` : response.error?.message);
  return response.data;
};
const clients = [];
const ids = [];
let spaceId;
const uploadedImages = [];
let secondSpace;
try {
  for (const label of ['admin', 'owner', 'customer-a', 'customer-b', 'viewer']) {
    const client = makeClient();
    const email = `zelupia-flow-${randomUUID()}@example.test`;
    const result = await success(
      client.auth.signUp({ email, password: `X!${randomBytes(24).toString('hex')}` }),
      `Criar ${label}`,
    );
    const id = result.user.id;
    assert.match(id, /^[0-9a-f-]{36}$/);
    ids.push(id);
    clients.push(client);
    await success(
      client
        .from('profiles')
        .update({ display_name: `Teste ${label}` })
        .eq('id', id)
        .select('id')
        .single(),
      'Perfil criado pelo trigger',
    );
  }
  const [admin, owner, alpha, beta, viewer] = clients;
  // Provisionamento administrativo exclusivo do teste; asserções usam JWTs reais.
  sql(`insert into private.platform_admins(user_id) values ('${ids[0]}'::uuid);`);
  assert.equal((await success(alpha.rpc('my_access')))[0].is_admin, false);
  assert.equal((await success(admin.rpc('my_access')))[0].is_admin, true);
  assert.equal((await admin.rpc('admin_customers')).error?.code, '42501', 'Admin sem MFA bloqueado pela API');
  const factor = await success(admin.auth.mfa.enroll({ factorType: 'totp', friendlyName: 'Teste descartável' }));
  assert.equal((await admin.rpc('admin_customers')).error?.code, '42501', 'Cadastro sem verificação não libera admin');
  await success(
    admin.auth.mfa.challengeAndVerify({ factorId: factor.id, code: totp(factor.totp.secret) }),
    'Verificar TOTP real',
  );
  assert.equal((await admin.auth.mfa.getAuthenticatorAssuranceLevel()).data.currentLevel, 'aal2');
  await success(admin.rpc('admin_customers'), 'Admin com TOTP real autorizado');
  console.log('MFA obrigatório no banco: API recusa admin sem fator e aceita somente após TOTP real.');

  assert.equal(
    (await alpha.rpc('dashboard_metrics', { p_space: null, p_from: '2026-01-01', p_to: '2026-12-31' })).error?.code,
    '42501',
  );
  assert.equal((await alpha.rpc('admin_customers')).error?.code, '42501');
  assert.equal((await alpha.rpc('audit_events')).error?.code, '42501');
  console.log('Papéis reais: cliente não acessa métricas, clientes globais ou auditoria.');

  spaceId = await success(
    owner.rpc('create_space', {
      p_name: 'Espaço de teste isolado',
      p_category: 'barbearia',
      p_city: 'Cidade de Teste',
      p_neighborhood: 'Centro',
      p_terms_version: '2026-11-20',
      p_marketing: false,
    }),
  );
  secondSpace = await success(
    beta.rpc('create_space', {
      p_name: 'Segundo espaço de teste',
      p_category: 'unhas',
      p_city: 'Cidade de Teste',
      p_neighborhood: 'Centro',
      p_terms_version: '2026-11-20',
      p_marketing: false,
    }),
  );
  const anon = makeClient();
  // Fotos do espaço: envio real pelo Storage, URL pública e isolamento entre espaços.
  const coverPath = `${spaceId}/cover-${randomUUID()}.webp`;
  const imageBytes = new Blob([randomBytes(256)], { type: 'image/webp' });
  await success(
    owner.storage.from('space-images').upload(coverPath, imageBytes, { contentType: 'image/webp' }),
    'Enviar capa',
  );
  uploadedImages.push({ client: owner, path: coverPath });
  assert.ok(
    (
      await beta.storage
        .from('space-images')
        .upload(`${spaceId}/cover-${randomUUID()}.webp`, imageBytes, { contentType: 'image/webp' })
    ).error,
    'Outro usuário não envia foto para este espaço',
  );
  await success(owner.rpc('set_space_image', { p_space: spaceId, p_kind: 'cover', p_path: coverPath }), 'Salvar capa');
  const publicUrl = owner.storage.from('space-images').getPublicUrl(coverPath).data.publicUrl;
  assert.equal((await fetch(publicUrl)).status, 200, 'Capa acessível pela URL pública');
  console.log('Fotos: envio de capa, URL pública e bloqueio de envio por terceiros verificados.');
  assert.deepEqual(await success(anon.from('establishments').select('id').eq('id', spaceId)), []);
  assert.equal((await owner.rpc('review_space', { p_id: spaceId, p_status: 'approved' })).error?.code, '42501');
  await success(admin.rpc('review_space', { p_id: spaceId, p_status: 'approved' }));
  assert.equal((await success(anon.from('establishments').select('id').eq('id', spaceId))).length, 1);
  assert.equal(
    (
      await alpha.rpc('save_service', {
        p_space: spaceId,
        p_id: null,
        p_name: 'Ataque',
        p_category: 'barbearia',
        p_price: 1,
        p_duration: 30,
        p_buffer: 0,
        p_active: true,
      })
    ).error?.code,
    '42501',
  );
  const serviceId = await success(
    owner.rpc('save_service', {
      p_space: spaceId,
      p_id: null,
      p_name: 'Corte para teste',
      p_category: 'barbearia',
      p_price: 5000,
      p_duration: 30,
      p_buffer: 15,
      p_active: true,
    }),
  );
  const professionalId = await success(
    owner.rpc('save_professional', {
      p_space: spaceId,
      p_id: null,
      p_name: 'Profissional de teste',
      p_bio: 'Somente teste',
      p_active: true,
      p_services: [serviceId],
    }),
  );
  let day = new Date(Date.now() + 3 * 86400000).toISOString().slice(0, 10);
  const weekday = new Date(`${day}T12:00:00Z`).getUTCDay();
  await success(
    owner.rpc('save_hours', {
      p_professional: professionalId,
      p_id: null,
      p_weekday: weekday,
      p_start: 540,
      p_end: 1080,
    }),
  );
  await success(
    // Conta existente ligada como Funcionário ao profissional (sem senha provisória).
    owner.rpc('give_professional_access', {
      p_professional: professionalId,
      p_email: (await viewer.auth.getUser()).data.user.email,
    }),
  );
  assert.equal(
    (
      await viewer.rpc('save_service', {
        p_space: spaceId,
        p_id: null,
        p_name: 'Ataque viewer',
        p_category: 'barbearia',
        p_price: 1,
        p_duration: 30,
        p_buffer: 0,
        p_active: true,
      })
    ).error?.code,
    '42501',
  );
  assert.equal(
    (
      await owner.rpc('save_space', {
        p_id: secondSpace,
        p_name: 'Ataque cruzado',
        p_description: '',
        p_category: 'unhas',
        p_city: 'Cidade de Teste',
        p_neighborhood: 'Centro',
        p_timezone: 'America/Fortaleza',
        p_notice: 120,
      })
    ).error?.code,
    '42501',
  );
  assert.equal(
    (
      await viewer.rpc('give_professional_access', {
        p_professional: professionalId,
        p_email: (await alpha.auth.getUser()).data.user.email,
      })
    ).error?.code,
    '42501',
  );
  console.log(
    'Espaços: aprovação, catálogo, profissionais, expediente, acesso de funcionário e isolamento entre empresas verificados.',
  );

  const slots = await success(
    anon.rpc('available_slots', { p_professional: professionalId, p_service: serviceId, p_day: day }),
  );
  assert.ok(slots.length > 8);
  assert.equal(new Date(slots[0].ends_at) - new Date(slots[0].starts_at), 45 * 60000);
  assert.equal(Object.keys(slots[0]).sort().join(','), 'ends_at,starts_at');
  const book = (client, slot, key = randomUUID(), price = 5000) =>
    client.rpc('book_appointment', {
      p_professional: professionalId,
      p_service: serviceId,
      p_starts_at: slot.starts_at,
      p_key: key,
      p_expected_price: price,
      p_expected_duration: 45,
    });
  assert.equal((await book(alpha, slots[0], randomUUID(), 1)).error?.code, '22023');
  const race = await Promise.all([book(alpha, slots[0]), book(beta, slots[0])]);
  assert.equal(race.filter((result) => !result.error).length, 1, 'Exatamente uma reserva concorrente deve vencer');
  const winnerIndex = race.findIndex((result) => !result.error);
  const winner = winnerIndex === 0 ? alpha : beta;
  const loser = winnerIndex === 0 ? beta : alpha;
  const firstId = race[winnerIndex].data;
  const retryKey = randomUUID();
  const duplicate = await Promise.all([book(loser, slots[4], retryKey), book(loser, slots[4], retryKey)]);
  assert.equal(duplicate[0].error, null);
  assert.equal(duplicate[1].error, null);
  assert.equal(duplicate[0].data, duplicate[1].data, 'Duplo clique retorna uma reserva só');
  const secondId = duplicate[0].data;
  assert.equal((await loser.rpc('change_appointment', { p_id: firstId, p_status: 'cancelled' })).error?.code, '42501');
  const reschedules = await Promise.all([
    winner.rpc('reschedule_appointment', {
      p_id: firstId,
      p_starts_at: slots[8].starts_at,
      p_key: randomUUID(),
      p_expected_price: 5000,
      p_expected_duration: 45,
    }),
    loser.rpc('reschedule_appointment', {
      p_id: secondId,
      p_starts_at: slots[8].starts_at,
      p_key: randomUUID(),
      p_expected_price: 5000,
      p_expected_duration: 45,
    }),
  ]);
  assert.equal(reschedules.filter((result) => !result.error).length, 1, 'Remarcação concorrente não sobrepõe agenda');
  const fresh = await success(
    anon.rpc('available_slots', { p_professional: professionalId, p_service: serviceId, p_day: day }),
  );
  const target = fresh.at(-1);
  const blockRace = await Promise.all([
    book(alpha, target),
    owner.rpc('create_block', {
      p_professional: professionalId,
      p_starts_at: target.starts_at,
      p_ends_at: target.ends_at,
    }),
  ]);
  assert.equal(
    blockRace.filter((result) => !result.error).length,
    1,
    'Reserva e bloqueio não podem ocupar o mesmo horário',
  );
  console.log(
    'Agenda real: preço/duração, dados públicos mínimos, duas reservas simultâneas, clique duplo, remarcação concorrente e bloqueio concorrente aprovados.',
  );

  const customerRows = await success(
    alpha.rpc('list_appointments', { p_scope: 'customer', p_space: null, p_from: day, p_to: day }),
  );
  const directOwn = await success(alpha.from('calendar_entries').select('id').eq('establishment_id', spaceId));
  assert.deepEqual(
    customerRows
      .filter((row) => row.establishment_id === spaceId)
      .map((row) => row.id)
      .sort(),
    directOwn.map((row) => row.id).sort(),
  );
  assert.equal(
    (await alpha.rpc('list_appointments', { p_scope: 'space', p_space: spaceId, p_from: day, p_to: day })).error?.code,
    '42501',
  );
  const metrics = await success(owner.rpc('dashboard_metrics', { p_space: spaceId, p_from: day, p_to: day }));
  assert.ok(metrics.appointments >= 2);
  assert.equal(metrics.booked_cents, metrics.confirmed * 5000);
  await success(winner.rpc('change_appointment', { p_id: firstId, p_status: 'cancelled' }));
  await success(winner.rpc('change_appointment', { p_id: firstId, p_status: 'cancelled' }));
  assert.equal(
    (await owner.rpc('change_appointment', { p_id: secondId, p_status: 'completed' })).error?.code,
    '22023',
    'Não concluir atendimento futuro',
  );
  await success(admin.rpc('review_space', { p_id: spaceId, p_status: 'suspended' }));
  assert.deepEqual(
    await success(anon.rpc('available_slots', { p_professional: professionalId, p_service: serviceId, p_day: day })),
    [],
  );
  console.log(
    'Painéis: dados agregados do banco, agenda por usuário/empresa, cancelamento idempotente e suspensão verificados.',
  );
} finally {
  // Arquivos do Storage são removidos pela API (o Storage não permite apagar direto na tabela).
  for (const image of uploadedImages) await image.client.storage.from('space-images').remove([image.path]);
  const spaceIds = [spaceId, secondSpace].filter(Boolean);
  assert.ok([...ids, ...spaceIds].every((id) => /^[0-9a-f-]{36}$/.test(id)));
  if (spaceIds.length) {
    const list = spaceIds.map((id) => `'${id}'::uuid`).join(',');
    sql(
      `begin; delete from private.reschedule_requests where appointment_id in(select id from public.calendar_entries where establishment_id in(${list})); delete from public.calendar_entries where establishment_id in(${list}); delete from private.audit_log where establishment_id in(${list}); delete from private.legal_acceptances where establishment_id in(${list}); delete from private.space_marketing_consent where establishment_id in(${list}); delete from public.weekly_availability where establishment_id in(${list}); delete from public.professional_services where establishment_id in(${list}); delete from public.professionals where establishment_id in(${list}); delete from public.services where establishment_id in(${list}); delete from public.establishment_members where establishment_id in(${list}); delete from public.establishments where id in(${list}); commit;`,
    );
  }
  if (ids.length)
    sql(
      `delete from auth.users where id in(${ids.map((id) => `'${id}'::uuid`).join(',')}) and email like 'zelupia-flow-%@example.test';`,
    );
  console.log('Contas e dados temporários desta suíte removidos; dados existentes preservados.');
}
