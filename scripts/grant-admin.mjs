// Mantido só por compatibilidade: "npm run admin:grant -- email" agora usa o script seguro do Super Admin.
process.argv.splice(2, 0, 'definir');
await import('./superadmin.mjs');
