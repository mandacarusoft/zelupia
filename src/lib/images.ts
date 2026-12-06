import { requireSupabase } from './supabase';
import {
  centerCrop,
  IMAGE_SPECS,
  PROFESSIONAL_PHOTO,
  validateImageFile,
  type CropRect,
  type SpaceImageKind,
} from './image-crop';

export { IMAGE_SPECS, type SpaceImageKind };

/**
 * Grava o desenho em WebP (leve). Os navegadores do iPhone/iPad não gravam WebP: em vez de dar erro,
 * entregam PNG (pesado e recusado pelo armazenamento). Nesse caso, gravamos em JPEG, que também é leve.
 */
async function encodeImage(canvas: HTMLCanvasElement, quality: number): Promise<Blob> {
  const toBlob = (type: string) => new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, type, quality));
  const webp = await toBlob('image/webp');
  if (webp && webp.type === 'image/webp') return webp;
  const jpeg = await toBlob('image/jpeg');
  if (!jpeg) throw new Error('Seu navegador não conseguiu converter a imagem.');
  return jpeg;
}

/** Extensão do arquivo conforme o formato que o navegador gravou. */
function extensionOf(blob: Blob) {
  return blob.type === 'image/jpeg' ? 'jpg' : 'webp';
}
export const SPACE_IMAGES_BUCKET = 'space-images';

/** URL pública da imagem enviada, ou null quando o espaço ainda não tem foto. */
export function spaceImageUrl(path: string | null | undefined): string | null {
  if (!path) return null;
  return requireSupabase().storage.from(SPACE_IMAGES_BUCKET).getPublicUrl(path).data.publicUrl;
}

/** Recorta, reduz e converte a foto (WebP, ou JPEG no iPhone) no tamanho certo para capa ou logo. */
export async function prepareSpaceImage(file: File, kind: SpaceImageKind): Promise<Blob> {
  const problem = validateImageFile(file);
  if (problem) throw new Error(problem);
  const spec = IMAGE_SPECS[kind];
  const bitmap = await createImageBitmap(file).catch(() => {
    throw new Error('Não foi possível ler esta imagem. Tente outra foto.');
  });
  try {
    if (bitmap.width < 200 || bitmap.height < 200)
      throw new Error('A imagem é muito pequena. Use pelo menos 200×200 pixels.');
    const crop = centerCrop(bitmap.width, bitmap.height, spec.width, spec.height);
    // Não amplia fotos pequenas: mantém a nitidez original.
    const scale = Math.min(1, spec.width / crop.width);
    const canvas = document.createElement('canvas');
    canvas.width = Math.round(crop.width * scale);
    canvas.height = Math.round(crop.height * scale);
    const context = canvas.getContext('2d');
    if (!context) throw new Error('Seu navegador não conseguiu processar a imagem.');
    context.imageSmoothingQuality = 'high';
    context.drawImage(bitmap, crop.x, crop.y, crop.width, crop.height, 0, 0, canvas.width, canvas.height);
    return await encodeImage(canvas, 0.85);
  } finally {
    bitmap.close();
  }
}

/** Envia a nova foto, troca no cadastro do espaço e apaga a anterior. */
export async function uploadSpaceImage(spaceId: string, kind: SpaceImageKind, file: File): Promise<string> {
  const client = requireSupabase();
  const blob = await prepareSpaceImage(file, kind);
  const path = `${spaceId}/${kind}-${crypto.randomUUID()}.${extensionOf(blob)}`;
  const upload = await client.storage
    .from(SPACE_IMAGES_BUCKET)
    .upload(path, blob, { contentType: blob.type, cacheControl: '31536000', upsert: false });
  if (upload.error) throw upload.error;
  const saved = await client.rpc('set_space_image', { p_space: spaceId, p_kind: kind, p_path: path });
  if (saved.error) {
    await client.storage.from(SPACE_IMAGES_BUCKET).remove([path]);
    throw saved.error;
  }
  if (saved.data) await client.storage.from(SPACE_IMAGES_BUCKET).remove([saved.data]);
  return path;
}

/** Remove a foto (o espaço volta a usar a imagem ilustrativa da categoria). */
export async function removeSpaceImage(spaceId: string, kind: SpaceImageKind): Promise<void> {
  const client = requireSupabase();
  const saved = await client.rpc('set_space_image', {
    p_space: spaceId,
    p_kind: kind,
    p_path: null as unknown as string,
  });
  if (saved.error) throw saved.error;
  if (saved.data) await client.storage.from(SPACE_IMAGES_BUCKET).remove([saved.data]);
}

/** URL pública de qualquer arquivo do bucket de imagens (ex.: foto do profissional). */
export const publicImageUrl = spaceImageUrl;

/** Recorta na posição escolhida, reduz e converte (WebP, ou JPEG no iPhone). */
export async function renderCrop(
  file: File,
  crop: CropRect,
  output: { width: number; height: number; quality: number },
): Promise<Blob> {
  const problem = validateImageFile(file);
  if (problem) throw new Error(problem);
  const bitmap = await createImageBitmap(file).catch(() => {
    throw new Error('Não foi possível ler esta imagem. Tente outra foto.');
  });
  try {
    if (bitmap.width < 120 || bitmap.height < 120)
      throw new Error('A imagem é muito pequena. Use pelo menos 120×120 pixels.');
    const scale = Math.min(1, output.width / crop.width);
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(crop.width * scale));
    canvas.height = Math.max(1, Math.round(crop.height * scale));
    const context = canvas.getContext('2d');
    if (!context) throw new Error('Seu navegador não conseguiu processar a imagem.');
    context.imageSmoothingQuality = 'high';
    context.drawImage(bitmap, crop.x, crop.y, crop.width, crop.height, 0, 0, canvas.width, canvas.height);
    return await encodeImage(canvas, output.quality);
  } finally {
    bitmap.close();
  }
}

/** Envia a foto do profissional já recortada, troca no cadastro e apaga a anterior. */
export async function uploadProfessionalPhoto(spaceId: string, professionalId: string, file: File, crop: CropRect) {
  const client = requireSupabase();
  const blob = await renderCrop(file, crop, PROFESSIONAL_PHOTO);
  const path = `${spaceId}/professional-${crypto.randomUUID()}.${extensionOf(blob)}`;
  const upload = await client.storage
    .from(SPACE_IMAGES_BUCKET)
    .upload(path, blob, { contentType: blob.type, cacheControl: '31536000', upsert: false });
  if (upload.error) throw upload.error;
  const saved = await client.rpc('set_professional_photo', { p_professional: professionalId, p_path: path });
  if (saved.error) {
    await client.storage.from(SPACE_IMAGES_BUCKET).remove([path]);
    throw saved.error;
  }
  if (saved.data) await client.storage.from(SPACE_IMAGES_BUCKET).remove([saved.data]);
  return path;
}

export async function removeProfessionalPhoto(professionalId: string) {
  const client = requireSupabase();
  const saved = await client.rpc('set_professional_photo', {
    p_professional: professionalId,
    p_path: null as unknown as string,
  });
  if (saved.error) throw saved.error;
  if (saved.data) await client.storage.from(SPACE_IMAGES_BUCKET).remove([saved.data]);
}

export const AVATARS_BUCKET = 'avatars';
/** Foto de perfil da conta: 256×256 em WebP (≈10 KB), ou JPEG no iPhone. */
const AVATAR = { width: 256, height: 256, quality: 0.8 };

export function avatarUrl(path: string | null | undefined): string | null {
  if (!path) return null;
  return requireSupabase().storage.from(AVATARS_BUCKET).getPublicUrl(path).data.publicUrl;
}

/** Envia a foto de perfil já recortada, troca no perfil e apaga a anterior. */
export async function uploadAvatar(userId: string, file: File, crop: CropRect) {
  const client = requireSupabase();
  const blob = await renderCrop(file, crop, AVATAR);
  const path = `${userId}/avatar-${crypto.randomUUID()}.${extensionOf(blob)}`;
  const upload = await client.storage
    .from(AVATARS_BUCKET)
    .upload(path, blob, { contentType: blob.type, cacheControl: '31536000', upsert: false });
  if (upload.error) throw upload.error;
  const saved = await client.rpc('set_my_avatar', { p_path: path });
  if (saved.error) {
    await client.storage.from(AVATARS_BUCKET).remove([path]);
    throw saved.error;
  }
  if (saved.data) await client.storage.from(AVATARS_BUCKET).remove([saved.data]);
  return path;
}

export async function removeAvatar() {
  const client = requireSupabase();
  const saved = await client.rpc('set_my_avatar', { p_path: null as unknown as string });
  if (saved.error) throw saved.error;
  if (saved.data) await client.storage.from(AVATARS_BUCKET).remove([saved.data]);
}
