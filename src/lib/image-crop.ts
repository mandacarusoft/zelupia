// Regras puras das fotos do espaço (sem Supabase), testáveis isoladamente.
export type SpaceImageKind = 'cover' | 'logo';
export type CropRect = { x: number; y: number; width: number; height: number };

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

/** Foto de perfil dos profissionais: pequena (≈15–30 KB em WebP), suficiente para avatar e cartão. */
export const PROFESSIONAL_PHOTO = { width: 400, height: 400, quality: 0.8 };

/**
 * Posição escolhida no editor (arrastar + zoom) convertida em recorte da imagem original.
 * - frame: tamanho do quadro na tela (px), com a proporção do recorte final
 * - zoom: 1 = a imagem cobre o quadro exatamente; maior = aproxima
 * - offset: deslocamento da imagem em relação ao centro do quadro (px na tela)
 */
export function viewCrop(
  source: { width: number; height: number },
  frame: { width: number; height: number },
  zoom: number,
  offset: { x: number; y: number },
): { crop: CropRect; offset: { x: number; y: number }; scale: number } {
  const scale = Math.max(frame.width / source.width, frame.height / source.height) * Math.max(1, zoom);
  const shownWidth = source.width * scale;
  const shownHeight = source.height * scale;
  // A imagem nunca deixa espaço vazio dentro do quadro.
  const maxX = (shownWidth - frame.width) / 2;
  const maxY = (shownHeight - frame.height) / 2;
  const x = Math.min(maxX, Math.max(-maxX, offset.x));
  const y = Math.min(maxY, Math.max(-maxY, offset.y));
  const left = (shownWidth - frame.width) / 2 - x;
  const top = (shownHeight - frame.height) / 2 - y;
  return {
    scale,
    offset: { x, y },
    crop: {
      x: Math.round(left / scale),
      y: Math.round(top / scale),
      width: Math.round(frame.width / scale),
      height: Math.round(frame.height / scale),
    },
  };
}
