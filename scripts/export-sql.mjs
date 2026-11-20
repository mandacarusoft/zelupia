import { readdir, readFile, mkdir, writeFile } from 'node:fs/promises';
const migrations = (await readdir('supabase/migrations')).filter((name) => name.endsWith('.sql')).sort();
const parts = await Promise.all(
  migrations.map(async (name) => `-- Migration: ${name}\n${await readFile(`supabase/migrations/${name}`, 'utf8')}`),
);
await mkdir('database', { recursive: true });
await writeFile(
  'database/zelupia.sql',
  `-- ZELUPIA: estrutura consolidada. Gerado por npm run db:export.\n-- Executar uma vez em banco Supabase NOVO, após provisionar Auth e roles.\n-- Não executar no lugar de migrations em banco já inicializado.\n-- Sem usuários, senhas, chaves ou dados privados.\nBEGIN;\n${parts.join('\n\n')}\nCOMMIT;\n`,
);
const seed = await readFile('supabase/seed.sql', 'utf8');
await writeFile('database/seed.sql', seed);
await writeFile(
  'database/zelupia-completo.sql',
  `-- ZELUPIA: estrutura E dados FICTÍCIOS para ambiente de desenvolvimento novo.\n-- Requer infraestrutura Supabase Auth/roles já provisionada.\n-- Não reaplicar em banco inicializado, não usar seed em produção.\nBEGIN;\n${parts.join('\n\n')}\n${seed}\nCOMMIT;\n`,
);
console.log('Gerados SQLs de estrutura, seed e arquivo completo para desenvolvimento em database/.');
