import { useEffect, useMemo, useState } from 'react';
import QRCode from 'qrcode';
import { Check, Copy, QrCode } from 'lucide-react';
import { PIX_KEY_LABELS, pixPayload, type PixKeyType } from '../../lib/pix';
import { brl } from '../../lib/billing';

type Props = {
  keyType: PixKeyType;
  pixKey: string;
  holder: string;
  city: string;
  amountCents: number;
  description?: string;
  txid?: string;
};

function CopyButton({ text, label }: { text: string; label: string }) {
  const [copied, setCopied] = useState(false);
  async function copy() {
    try {
      await navigator.clipboard.writeText(text);
    } catch {
      // Navegadores sem permissão de área de transferência: seleção manual.
      const area = document.createElement('textarea');
      area.value = text;
      document.body.appendChild(area);
      area.select();
      document.execCommand('copy');
      area.remove();
    }
    setCopied(true);
    window.setTimeout(() => setCopied(false), 2500);
  }
  return (
    <button type="button" className="secondary-button" onClick={() => void copy()}>
      {copied ? <Check size={16} /> : <Copy size={16} />} {copied ? 'Copiado!' : label}
    </button>
  );
}

export function PixPayment({ keyType, pixKey, holder, city, amountCents, description, txid }: Props) {
  const code = useMemo(
    () => (pixKey ? pixPayload({ key: pixKey, name: holder, city, amountCents, description, txid }) : ''),
    [pixKey, holder, city, amountCents, description, txid],
  );
  const [qr, setQr] = useState('');
  useEffect(() => {
    let alive = true;
    if (!code) return;
    QRCode.toDataURL(code, { margin: 1, width: 240, color: { dark: '#241a36', light: '#ffffff' } })
      .then((url) => alive && setQr(url))
      .catch(() => alive && setQr(''));
    return () => {
      alive = false;
    };
  }, [code]);

  if (!pixKey)
    return (
      <div className="notice">
        A Zelupia ainda não cadastrou a chave PIX. Fale com a administração para receber os dados de pagamento.
      </div>
    );

  return (
    <div className="pix-card">
      <div className="pix-qr">
        {qr ? <img src={qr} alt="QR Code PIX" width={200} height={200} /> : <QrCode size={64} aria-hidden="true" />}
        <small>Abra o app do seu banco, escolha PIX e leia o QR Code.</small>
      </div>
      <div className="pix-details">
        {amountCents > 0 && (
          <div className="pix-amount">
            <span>Valor</span>
            <strong>{brl(amountCents)}</strong>
          </div>
        )}
        <dl>
          <div>
            <dt>Chave PIX {keyType ? `(${PIX_KEY_LABELS[keyType as Exclude<PixKeyType, ''>]})` : ''}</dt>
            <dd>{pixKey}</dd>
          </div>
          {holder && (
            <div>
              <dt>Favorecido</dt>
              <dd>{holder}</dd>
            </div>
          )}
        </dl>
        <div className="pix-actions">
          <CopyButton text={pixKey} label="Copiar chave" />
          <CopyButton text={code} label="Copiar PIX copia e cola" />
        </div>
        <details className="pix-code">
          <summary>Ver código copia e cola</summary>
          <code>{code}</code>
        </details>
      </div>
    </div>
  );
}
