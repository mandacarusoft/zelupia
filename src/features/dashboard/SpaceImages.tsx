import { useRef, useState } from 'react';
import { Camera, ImagePlus, Trash2 } from 'lucide-react';
import { friendlyError } from '../../lib/errors';
import { IMAGE_SPECS, removeSpaceImage, spaceImageUrl, uploadSpaceImage, type SpaceImageKind } from '../../lib/images';

type Props = {
  space: { id: string; name: string; image_path: string; cover_path: string | null; logo_path: string | null };
  canManage: boolean;
  changed: () => void;
};

/** Capa e foto de perfil do espaço, com prévia de como aparecem para os clientes. */
export function SpaceImages({ space, canManage, changed }: Props) {
  const [busy, setBusy] = useState<SpaceImageKind | ''>('');
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const coverInput = useRef<HTMLInputElement>(null);
  const logoInput = useRef<HTMLInputElement>(null);
  const cover = spaceImageUrl(space.cover_path) ?? space.image_path;
  const logo = spaceImageUrl(space.logo_path);

  async function send(kind: SpaceImageKind, file: File | undefined) {
    if (!file || busy) return;
    setBusy(kind);
    setError('');
    setMessage('');
    try {
      await uploadSpaceImage(space.id, kind, file);
      setMessage(kind === 'cover' ? 'Capa atualizada.' : 'Foto de perfil atualizada.');
      changed();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy('');
      if (coverInput.current) coverInput.current.value = '';
      if (logoInput.current) logoInput.current.value = '';
    }
  }
  async function remove(kind: SpaceImageKind) {
    if (busy) return;
    setBusy(kind);
    setError('');
    setMessage('');
    try {
      await removeSpaceImage(space.id, kind);
      setMessage(kind === 'cover' ? 'Capa removida.' : 'Foto de perfil removida.');
      changed();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy('');
    }
  }

  const fileInput = (kind: SpaceImageKind, ref: React.RefObject<HTMLInputElement | null>) => (
    <input
      ref={ref}
      type="file"
      accept="image/jpeg,image/png,image/webp"
      hidden
      onChange={(event) => void send(kind, event.target.files?.[0])}
    />
  );

  return (
    <div className="space-images">
      <div className="space-images-heading">
        <h3>Fotos do espaço</h3>
        <p className="field-caption">
          A capa aparece no catálogo e no topo da sua página; a foto de perfil (logo) identifica seu negócio. Use JPG,
          PNG ou WebP de até 15 MB. Ajustamos o recorte automaticamente: capa em {IMAGE_SPECS.cover.width}×
          {IMAGE_SPECS.cover.height} e perfil quadrado.
        </p>
      </div>
      <div className="space-images-preview">
        <div className={`space-cover${busy === 'cover' ? ' is-busy' : ''}`}>
          <img src={cover} alt={`Capa de ${space.name}`} />
          {!space.cover_path && <span className="space-cover-hint">Imagem ilustrativa · envie sua capa</span>}
          {canManage && (
            <div className="space-image-actions">
              <button
                type="button"
                className="image-button"
                disabled={Boolean(busy)}
                onClick={() => coverInput.current?.click()}
              >
                <ImagePlus size={16} />{' '}
                {busy === 'cover' ? 'Enviando…' : space.cover_path ? 'Trocar capa' : 'Enviar capa'}
              </button>
              {space.cover_path && (
                <button
                  type="button"
                  className="image-button subtle"
                  disabled={Boolean(busy)}
                  aria-label="Remover capa"
                  onClick={() => void remove('cover')}
                >
                  <Trash2 size={16} />
                </button>
              )}
            </div>
          )}
        </div>
        <div className={`space-logo${busy === 'logo' ? ' is-busy' : ''}`}>
          {logo ? (
            <img src={logo} alt={`Foto de perfil de ${space.name}`} />
          ) : (
            <span className="space-logo-initial" aria-hidden="true">
              {space.name.trim().charAt(0).toUpperCase()}
            </span>
          )}
          {canManage && (
            <button
              type="button"
              className="space-logo-button"
              disabled={Boolean(busy)}
              aria-label={logo ? 'Trocar foto de perfil' : 'Enviar foto de perfil'}
              onClick={() => logoInput.current?.click()}
            >
              <Camera size={16} />
            </button>
          )}
        </div>
        {canManage && space.logo_path && (
          <button
            type="button"
            className="text-button danger-text space-logo-remove"
            disabled={Boolean(busy)}
            onClick={() => void remove('logo')}
          >
            Remover foto de perfil
          </button>
        )}
      </div>
      {fileInput('cover', coverInput)}
      {fileInput('logo', logoInput)}
      {error && (
        <div className="notice error" role="alert">
          {error}
        </div>
      )}
      {message && (
        <div className="notice success" role="status">
          {message}
        </div>
      )}
    </div>
  );
}
