/** Endereço completo da página pública do espaço. */
export function spaceUrl(slug: string) {
  return `${window.location.origin}/espacos/${slug}`;
}
