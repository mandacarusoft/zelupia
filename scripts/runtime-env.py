"""Somente configuração local pública; nunca imprimir nem persistir chaves administrativas."""
import json
import re
import sys
from pathlib import Path

if sys.argv[1] == 'sanitize':
    path = Path('.tools/start.log')
    text = sys.stdin.read()
    text = re.sub(r'sb_secret_[\w-]+', '[REDACTED]', text)
    text = re.sub(r'eyJ[\w.-]{40,}', '[REDACTED]', text)
    path.write_text(text, encoding='utf-8')
elif sys.argv[1] == 'env':
    status = json.load(sys.stdin)
    key = status.get('PUBLISHABLE_KEY') or status.get('ANON_KEY') or status.get('publishable_key') or status.get('anon_key')
    url = status.get('API_URL') or status.get('api_url')
    if not key or not url:
        raise SystemExit('Campos públicos não encontrados: ' + ', '.join(status.keys()))
    if not url.startswith(('http://127.0.0.1:', 'http://localhost:')):
        raise SystemExit('URL não local recusada')
    Path('.env.local').write_text(f'VITE_SUPABASE_URL={url}\nVITE_SUPABASE_PUBLISHABLE_KEY={key}\n', encoding='utf-8')
    print('.env.local configurado com URL e chave pública locais; nenhuma chave administrativa exportada.')
