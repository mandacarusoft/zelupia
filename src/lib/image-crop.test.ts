import { describe, expect, it } from 'vitest';
import { centerCrop, validateImageFile } from './image-crop';

describe('Fotos do espaço', () => {
  it('recorta o centro de uma foto vertical para a capa 16:9', () => {
    expect(centerCrop(1000, 2000, 1600, 900)).toEqual({ x: 0, y: 719, width: 1000, height: 563 });
  });

  it('recorta o centro de uma foto larga para o logo quadrado', () => {
    expect(centerCrop(3000, 1000, 512, 512)).toEqual({ x: 1000, y: 0, width: 1000, height: 1000 });
  });

  it('aceita somente JPG, PNG e WebP de até 15 MB', () => {
    const file = (type: string, size: number) => ({ type, size }) as File;
    expect(validateImageFile(file('image/jpeg', 1000))).toBeNull();
    expect(validateImageFile(file('image/gif', 1000))).toMatch(/JPG, PNG ou WebP/);
    expect(validateImageFile(file('image/png', 16 * 1024 * 1024))).toMatch(/15 MB/);
  });
});
