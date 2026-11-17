# SQLs da Zelupia

- zelupia-completo.sql: arquivo único com estrutura, permissões, RLS e seed fictício, para um ambiente de desenvolvimento NOVO.
- zelupia.sql: somente estrutura, sem usuários nem dados de exemplo.
- seed.sql: somente exemplos determinísticos, reexecutáveis sem sobrescrever registros.

Gerados com npm run db:export. A fonte versionada está em supabase/migrations e supabase/seed.sql.

Os scripts exigem PostgreSQL 17+ e a infraestrutura do Supabase já provisionada (auth.users, auth.uid(), schemas e roles). Não são instaladores de Supabase em PostgreSQL puro. Em um projeto Supabase novo, preferir aplicação ordenada das migrations, que mantém o histórico. O arquivo consolidado não deve ser reaplicado sobre um banco já inicializado.

Não contêm credenciais, contas, arquivos ou dados privados. Dados futuros exigirão backup separado.
