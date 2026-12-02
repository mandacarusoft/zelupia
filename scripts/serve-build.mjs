// Prévia local das regras versionadas da Vercel; não substitui a verificação no domínio hospedado.
import { createServer } from 'node:http';
import { readFileSync, existsSync, statSync } from 'node:fs';
import { resolve, extname, sep } from 'node:path';
const config = JSON.parse(readFileSync('vercel.json', 'utf8'));
const root = resolve('dist');
const types = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.png': 'image/png',
  '.webp': 'image/webp',
  '.svg': 'image/svg+xml',
};
createServer((req, res) => {
  const path = new URL(req.url, 'http://localhost').pathname;
  const sendFile = (file) => {
    res.setHeader('Content-Type', types[extname(file)] || 'application/octet-stream');
    res.end(readFileSync(file));
  };
  for (const rule of config.routes) {
    if (rule.handle === 'filesystem') {
      const file = resolve(root, `.${path}`);
      if (file.startsWith(`${root}${sep}`) && existsSync(file) && statSync(file).isFile()) return sendFile(file);
      continue;
    }
    if (!new RegExp(`^${rule.src}$`).test(path)) continue;
    for (const [name, value] of Object.entries(rule.headers || {})) res.setHeader(name, value);
    if (rule.continue) continue;
    if (rule.status) {
      res.statusCode = rule.status;
      return res.end();
    }
    if (rule.dest) return sendFile(resolve(root, `.${rule.dest}`));
  }
  res.statusCode = 404;
  res.end();
}).listen(4179, '127.0.0.1', () => console.log('Prévia local das rotas: http://127.0.0.1:4179'));
