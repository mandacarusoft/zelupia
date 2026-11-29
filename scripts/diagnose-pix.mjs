// Diagnóstico do PIX dos espaços no banco LOCAL: npm run diagnostico:pix
import { execFileSync } from 'node:child_process';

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

console.log('\n1) Migration do PIX aplicada?');
const applied = sql(`select exists(select 1 from pg_proc where proname = 'booking_payment_info')
  and exists(select 1 from information_schema.columns where table_name = 'calendar_entries' and column_name = 'payment_status');`);
console.log(applied === 't' ? '   ✔ Sim' : `   ✖ NÃO (${applied || 'sem resposta'}) → rode: npm run db:migrate`);

if (applied === 't') {
  console.log('\n2) Cobrança de cada espaço (Painel → Cobrança):');
  const spaces = sql(`select e.name,
      case when s.establishment_id is null then 'nunca configurado'
        when not s.enabled then 'DESLIGADO'
        when s.pix_key = '' then 'ligado, mas SEM chave'
        else 'ligado' end,
      coalesce(s.deposit_percent::text || '%', '-'),
      case when coalesce(s.whatsapp, '') = '' then 'sem WhatsApp' else 'com WhatsApp' end
    from public.establishments e left join private.space_payment_settings s on s.establishment_id = e.id
    order by e.name;`);
  console.log(spaces ? spaces.replace(/^/gm, '   • ') : '   (nenhum espaço)');

  console.log('\n3) Últimos agendamentos:');
  const bookings =
    sql(`select e.name, coalesce(ce.service_name_snapshot, '-'), coalesce(ce.price_cents_snapshot, 0) / 100.0,
      coalesce(ce.payment_status, 'sem PIX'), to_char(ce.created_at at time zone 'America/Fortaleza', 'DD/MM HH24:MI')
    from public.calendar_entries ce join public.establishments e on e.id = ce.establishment_id
    where ce.kind = 'appointment' order by ce.created_at desc limit 5;`);
  console.log(bookings ? bookings.replace(/^/gm, '   • ') : '   (nenhum)');
}
console.log('');
