import { useRef, useState } from 'react';
import { Camera, Trash2, UserRound } from 'lucide-react';
import { ImageCropper } from '../../components/ImageCropper';
import { validateImageFile, type CropRect } from '../../lib/image-crop';
import { avatarUrl, removeAvatar, uploadAvatar } from '../../lib/images';
import { friendlyError } from '../../lib/errors';

/** Foto de perfil da conta: toque na foto para trocar, ajuste o enquadramento e salve. */
export function ProfileAvatar({
  userId,
  path,
  name,
  changed,
}: {
  userId: string;
  path: string | null;
  name: string;
  changed: () => void;
}) {
  const input = useRef<HTMLInputElement>(null);
  const [photo, setPhoto] = useState<{ file: File; crop: CropRect | null } | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const url = avatarUrl(path);
  function choose(file: File | undefined) {
    if (input.current) input.current.value = '';
    if (!file) return;
    const problem = validateImageFile(file);
    if (problem) return setError(problem);
    setError('');
    setPhoto({ file, crop: null });
  }
  async function save() {
    if (!photo?.crop || busy) return;
    setBusy(true);
    setError('');
    try {
      await uploadAvatar(userId, photo.file, photo.crop);
      setPhoto(null);
      changed();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  async function remove() {
    if (busy) return;
    setBusy(true);
    setError('');
    try {
      await removeAvatar();
      changed();
    } catch (cause) {
      setError(friendlyError(cause));
    } finally {
      setBusy(false);
    }
  }
  return (
    <div className="profile-avatar">
      <button
        type="button"
        className="account-avatar editable"
        onClick={() => input.current?.click()}
        aria-label={url ? 'Trocar foto de perfil' : 'Adicionar foto de perfil'}
        disabled={busy}
      >
        {url ? <img src={url} alt={`Foto de ${name}`} /> : <UserRound size={27} />}
        <span className="avatar-edit-badge" aria-hidden="true">
          <Camera size={13} />
        </span>
      </button>
      <input
        ref={input}
        type="file"
        accept="image/jpeg,image/png,image/webp"
        hidden
        onChange={(event) => choose(event.target.files?.[0])}
      />
      {photo && (
        <div className="avatar-editor surface" role="dialog" aria-label="Ajustar foto de perfil">
          <ImageCropper
            key={`${photo.file.name}:${photo.file.lastModified}:${photo.file.size}`}
            file={photo.file}
            onChange={(crop) => setPhoto({ file: photo.file, crop })}
          />
          <div className="row-actions">
            <button type="button" className="primary-button" disabled={busy || !photo.crop} onClick={() => void save()}>
              {busy ? 'Salvando…' : 'Salvar foto'}
            </button>
            <button type="button" className="text-button" onClick={() => setPhoto(null)}>
              Cancelar
            </button>
          </div>
        </div>
      )}
      {!photo && url && (
        <button
          type="button"
          className="text-button danger-text avatar-remove"
          disabled={busy}
          onClick={() => void remove()}
        >
          <Trash2 size={14} /> Remover foto
        </button>
      )}
      {error && (
        <div className="notice error" role="alert">
          {error}
        </div>
      )}
    </div>
  );
}
