// Regras puras das fotos do espaço (sem Supabase), testáveis isoladamente.
export type SpaceImageKind = 'cover' | 'logo';

// Capa em 16:9 e logo quadrado. As fotos são recortadas no centro e convertidas para WebP
// no navegador: ficam leves, com o mesmo formato em todo o site, e o original nunca sai do aparelho.
export const IMAGE_SPECS: Record<SpaceImageKind, { width: number; height: number; label: string }> = {
  cover: { width: 1600, height: 900, label: 'capa' },
  logo: { width: 512, height: 512, label: 'foto de perfil' },
};
const ACCEPTED_TYPES = ['image/jpeg', 'image/png', 'image/webp'];
const MAX_INPUT_BYTES = 15 * 1024 * 1024;

/** Calcula o recorte central que preenche a proporção de destino (como object-fit: cover). */
export function centerCrop(sourceWidth: number, sourceHeight: number, targetWidth: number, targetHeight: number) {
  const targetRatio = targetWidth / targetHeight;
  const sourceRatio = sourceWidth / sourceHeight;
  if (sourceRatio > targetRatio) {
    const width = Math.round(sourceHeight * targetRatio);
    return { x: Math.round((sourceWidth - width) / 2), y: 0, width, height: sourceHeight };
  }
  const height = Math.round(sourceWidth / targetRatio);
  return { x: 0, y: Math.round((sourceHeight - height) / 2), width: sourceWidth, height };
}

export function validateImageFile(file: File): string | null {
  if (!ACCEPTED_TYPES.includes(file.type)) return 'Envie uma imagem JPG, PNG ou WebP.';
  if (file.size > MAX_INPUT_BYTES) return 'A imagem passa de 15 MB. Escolha uma foto menor.';
  return null;
}
