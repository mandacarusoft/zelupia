import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), 'VITE_');
  const supabaseTarget = env.VITE_SUPABASE_URL || 'http://127.0.0.1:54321';
  return {
    plugins: [react(), tailwindcss()],
    build: {
      rollupOptions: {
        output: {
          // Bibliotecas em arquivos próprios: mudam pouco e ficam em cache entre deploys.
          manualChunks(id) {
            if (!id.includes('node_modules')) return undefined;
            if (id.includes('@supabase')) return 'supabase';
            if (/[\\/]node_modules[\\/](react|react-dom|react-router|react-router-dom|scheduler)[\\/]/.test(id))
              return 'react';
            if (id.includes('lucide-react')) return 'icons';
            return undefined;
          },
        },
      },
    },
    server: {
      // Repassa /supabase para o Supabase local: o celular só precisa acessar a porta do Vite.
      proxy: {
        // Só as APIs que o app usa. Studio e /pg (ferramenta que executa SQL sem senha no
        // Supabase local) NÃO passam pelo proxy: com o túnel aberto, seriam acessíveis de fora.
        '^/supabase/(rest|auth|storage|realtime)/v1(/|$)': {
          target: supabaseTarget,
          changeOrigin: true,
          ws: true,
          rewrite: (path) => path.replace(/^\/supabase/, ''),
        },
      },
      fs: {
        // Os acessos locais de teste nunca podem ser servidos ao navegador.
        deny: [
          '.env',
          '.env.*',
          '*.{crt,pem}',
          '**/.git/**',
          '**/.tools/**',
          '**/supabase/**',
          '**/database/**',
          '**/scripts/**',
        ],
      },
    },
  };
});
