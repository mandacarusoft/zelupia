// Por que um espaço não mostra horários? npm run diagnostico:agenda -- "Nome do espaço"
import { execFileSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';

const name = process.argv.slice(2).join(' ').trim();
const tag = `zl${randomBytes(6).toString('hex')}`;
const lit = (value) => `$${tag}$${value}$${tag}$`;
function sql(query) {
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
        '-q',
        '-At',
        '-F',
        ' | ',
      ],
      { input: query, stdio: ['pipe', 'pipe', 'pipe'] },
    )
      .toString()
      .trim();
  } catch (error) {
    return `ERRO: ${String(error.stderr || error.message).trim()}`;
  }
}
const ok = (cond, yes, no) => console.log(cond ? `   ✔ ${yes}` : `   ✖ ${no}`);

const filter = name ? `where e.name ilike '%' || ${lit(name)} || '%'` : '';
const spaces = sql(
  `select e.id, e.name from public.establishments e ${filter} order by e.created_at desc limit ${name ? 5 : 1};`,
);
if (!spaces || spaces.startsWith('ERRO')) {
  console.log(spaces || '\nNenhum espaço encontrado com esse nome.\n');
  process.exit(0);
}
for (const line of spaces.split('\n')) {
  const [id, spaceName] = line.split(' | ');
  console.log(`\n=== ${spaceName}`);
  const [review, published, billing, blocked, tz] =
    sql(`select e.review_status, e.published, st.status, st.blocked, e.timezone
    from public.establishments e cross join lateral private.billing_state(e.id) st where e.id = '${id}';`).split(' | ');
  ok(
    review === 'approved' && published === 't',
    'Aprovado e publicado',
    `Situação "${review}", publicado: ${published === 't' ? 'sim' : 'NÃO'} → Super Admin: Administração → Espaços → Aprovar`,
  );
  ok(blocked !== 't', `Assinatura: ${billing}`, `Assinatura bloqueada (${billing}) → Super Admin: Assinaturas`);

  const pros = sql(`select p.display_name, p.active,
      (select count(*) from public.professional_services ps join public.services s on s.id = ps.service_id where ps.professional_id = p.id and s.active),
      (select string_agg(distinct w.weekday::text, ',' order by w.weekday::text) from public.weekly_availability w where w.professional_id = p.id)
    from public.professionals p where p.establishment_id = '${id}' order by p.display_name;`);
  if (!pros) console.log('   ✖ Nenhum profissional cadastrado → Painel → Profissionais');
  const days = ['dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb'];
  for (const row of pros ? pros.split('\n') : []) {
    const [pName, active, services, weekdays] = row.split(' | ');
    console.log(`   Profissional ${pName}:`);
    ok(active === 't', '  ativo', '  INATIVO → Editar profissional → marcar "Profissional ativo"');
    ok(
      Number(services) > 0,
      `  faz ${services} serviço(s) ativo(s)`,
      '  não está ligado a nenhum serviço ativo → Editar profissional → "Serviços realizados"',
    );
    ok(
      Boolean(weekdays),
      `  expediente em: ${(weekdays || '')
        .split(',')
        .map((d) => days[Number(d)])
        .join(', ')}`,
      '  sem expediente → Painel → Horários',
    );
  }
  const slots = sql(`select count(*) from public.professionals p
      join public.professional_services ps on ps.professional_id = p.id
      cross join generate_series(0, 13) d
      cross join lateral private.available_slots(p.id, ps.service_id, ((now() at time zone '${tz}')::date + d), null) a
    where p.establishment_id = '${id}';`);
  ok(Number(slots) > 0, `Horários livres nos próximos 14 dias: ${slots}`, 'NENHUM horário livre nos próximos 14 dias');
}
console.log('');
