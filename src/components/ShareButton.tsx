import { useEffect, useRef, useState } from 'react';
import { Check, Copy, MoreHorizontal, Share2 } from 'lucide-react';

function canNativeShare() {
  return typeof navigator !== 'undefined' && typeof navigator.share === 'function';
}

/** Celular/tablet: a lista de apps do próprio aparelho é o melhor caminho. */
function prefersNativeShare() {
  return canNativeShare() && window.matchMedia?.('(pointer: coarse)').matches;
}

async function copyText(text: string) {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    // Navegadores sem permissão para a área de transferência: cópia pelo campo de texto.
    const field = document.createElement('textarea');
    field.value = text;
    field.setAttribute('readonly', '');
    field.style.position = 'absolute';
    field.style.left = '-9999px';
    document.body.appendChild(field);
    field.select();
    const ok = document.execCommand('copy');
    field.remove();
    return ok;
  }
}

/**
 * Botão "Compartilhar" do link do espaço.
 * No celular abre a lista de apps do aparelho; no computador abre um quadro com
 * Copiar, WhatsApp, Facebook e (quando o navegador permite) Mais opções.
 */
export function ShareButton({
  url,
  title,
  text,
  className = 'secondary-button',
  label = 'Compartilhar',
}: {
  url: string;
  title: string;
  text: string;
  className?: string;
  label?: string;
}) {
  const [open, setOpen] = useState(false);
  const [copied, setCopied] = useState(false);
  const box = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;
    const close = (event: MouseEvent | KeyboardEvent) => {
      if (event instanceof KeyboardEvent ? event.key === 'Escape' : !box.current?.contains(event.target as Node))
        setOpen(false);
    };
    document.addEventListener('mousedown', close);
    document.addEventListener('keydown', close);
    return () => {
      document.removeEventListener('mousedown', close);
      document.removeEventListener('keydown', close);
    };
  }, [open]);

  async function nativeShare() {
    try {
      await navigator.share({ title, text, url });
      setOpen(false);
    } catch {
      // A pessoa fechou a lista de apps: nada a fazer.
    }
  }

  async function copy() {
    if (await copyText(url)) {
      setCopied(true);
      window.setTimeout(() => setCopied(false), 2500);
    }
  }

  const message = `${text} ${url}`;
  return (
    <div className="share-box" ref={box}>
      <button
        type="button"
        className={className}
        aria-expanded={open}
        onClick={() => (prefersNativeShare() ? void nativeShare() : setOpen(!open))}
      >
        <Share2 size={16} /> {label}
      </button>
      {open && (
        <div className="share-panel surface" role="dialog" aria-label="Compartilhar este espaço">
          <strong>Compartilhar este espaço</strong>
          <div className="share-link">
            <input readOnly value={url} aria-label="Link do espaço" onFocus={(event) => event.target.select()} />
            <button type="button" className="secondary-button small" onClick={() => void copy()}>
              {copied ? <Check size={15} /> : <Copy size={15} />} {copied ? 'Copiado' : 'Copiar'}
            </button>
          </div>
          <div className="share-targets">
            <a href={`https://wa.me/?text=${encodeURIComponent(message)}`} target="_blank" rel="noreferrer">
              <span className="share-icon whatsapp">W</span>
              WhatsApp
            </a>
            <a
              href={`https://www.facebook.com/sharer/sharer.php?u=${encodeURIComponent(url)}`}
              target="_blank"
              rel="noreferrer"
            >
              <span className="share-icon facebook">f</span>
              Facebook
            </a>
            {canNativeShare() && (
              <button type="button" onClick={() => void nativeShare()}>
                <span className="share-icon more">
                  <MoreHorizontal size={18} />
                </span>
                Mais opções
              </button>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
