import { loadEnv } from 'vite';
import { fileURLToPath } from 'node:url';
import { resolve } from 'node:path';

export const legalFields = ['NAME', 'DOCUMENT', 'ADDRESS', 'CONTACT_EMAIL', 'DPO_NAME', 'DPO_EMAIL', 'FORUM_CITY'];

export function productionErrors(env) {
  const errors = [];
  for (const name of ['VITE_SITE_URL', 'VITE_SUPABASE_URL']) {
    try {
      const url = new URL(env[name]);
      if (url.protocol !== 'https:' || url.origin !== env[name] || url.username || url.password) throw new Error();
      if (name === 'VITE_SUPABASE_URL' && !/^[a-z0-9-]+\.supabase\.co$/.test(url.hostname)) throw new Error();
      if (/^(localhost|127\.|0\.|\[::1\])/.test(url.hostname)) throw new Error();
    } catch {
      errors.push(
        `${name}: configure uma origem HTTPS pública (Supabase: https://<projeto>.supabase.co), sem barra final.`,
      );
    }
  }
  const key = env.VITE_SUPABASE_PUBLISHABLE_KEY || '';
  let publicKey = /^sb_publishable_[\w-]+$/.test(key);
  if (!publicKey) {
    try {
      publicKey = JSON.parse(Buffer.from(key.split('.')[1], 'base64url').toString()).role === 'anon';
    } catch {
      /* Mensagem abaixo não exibe o valor da chave. */
    }
  }
  if (!publicKey) errors.push('VITE_SUPABASE_PUBLISHABLE_KEY: use somente uma chave pública publishable/anon.');
  for (const [name, value] of Object.entries(env)) {
    if (!name.startsWith('VITE_')) continue;
    let privileged = /sb_secret_|postgres(?:ql)?:\/\//i.test(value);
    try {
      privileged ||= JSON.parse(Buffer.from(value.split('.')[1], 'base64url').toString()).role === 'service_role';
    } catch {
      /* Não é JWT. */
    }
    if (/SECRET|SERVICE_ROLE|PASSWORD|DATABASE_URL|PRIVATE_KEY/i.test(name) || privileged)
      errors.push(`${name}: segredos não podem ser enviados ao navegador.`);
  }
  for (const field of legalFields) {
    const name = `VITE_LEGAL_${field}`;
    const value = env[name]?.trim();
    if (!value || /\[|\]|example\.|exemplo|preencher/i.test(value))
      errors.push(`${name}: preencha o dado público real.`);
    else if (field.endsWith('EMAIL') && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value))
      errors.push(`${name}: e-mail inválido.`);
  }
  return errors;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const errors = productionErrors({ ...loadEnv('production', process.cwd(), 'VITE_'), ...process.env });
  if (errors.length) {
    console.error(`Produção bloqueada:\n${errors.map((error) => `- ${error}`).join('\n')}`);
    process.exitCode = 1;
  } else console.log('Configuração pública de produção validada. Nenhum segredo foi exibido.');
}
