# Decisões

Interface mobile-first, identidade violeta/menta e logo fornecida preservadas. React Router para URLs e navegação; Tailwind com plugin oficial Vite. Referências: https://vite.dev/guide/ e https://tailwindcss.com/docs/installation/using-vite.

Após autorização explícita para instalação, adotado PostgreSQL 17 via Supabase CLI/Docker no Ubuntu-24.04/WSL já existente. MariaDB/XAMPP não foi usado nem alterado. CLI 3.2.0 e cliente supabase-js 2.119.0 fixados. Seguidas documentação oficial Docker Ubuntu e comandos --help da versão do CLI. CLI v3 usa destino local por padrão; não são passadas flags remotas.

Rede Docker dedicada zelupia-local com binding em 127.0.0.1. Sem Docker Desktop, API TCP do Docker, serviço de produção ou scripts destrutivos. Volumes preservados ao parar.

Catálogo passa a ser consultado no banco, sem fixtures de fallback. Categorias extensíveis por dados; ícones desconhecidos usam fallback visual. Sem avaliações e horários fictícios na interface. Auth real configurado e testado; interface de login posterior. Escrita na agenda negada até RPC completa.

SQL consolidado gerado a partir das migrations; seed separado para evitar inclusão acidental de dados fictícios em produção. Tipos gerados do banco, não duplicados manualmente.
