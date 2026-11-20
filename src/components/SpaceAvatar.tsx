import { spaceImageUrl } from '../lib/images';

/** Foto de perfil (logo) do espaço; sem foto, mostra a inicial do nome. */
export function SpaceAvatar({
  name,
  logoPath,
  size = 'small',
}: {
  name: string;
  logoPath: string | null | undefined;
  size?: 'small' | 'large';
}) {
  const url = spaceImageUrl(logoPath);
  return (
    <span className={`space-avatar ${size}`} aria-hidden="true">
      {url ? <img src={url} alt="" loading="lazy" /> : name.trim().charAt(0).toUpperCase()}
    </span>
  );
}
