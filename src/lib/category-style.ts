import {
  Bath,
  Brush,
  Crown,
  Droplets,
  Eye,
  Feather,
  Flower2,
  Footprints,
  Gem,
  Hand,
  Heart,
  Leaf,
  Paintbrush,
  Palette,
  Scissors,
  Smile,
  Sparkle,
  Sparkles,
  SprayCan,
  Star,
  Sun,
  Wind,
  type LucideIcon,
} from 'lucide-react';

/** Ícones que o Super Admin pode escolher para as categorias (beleza e bem-estar). */
export const CATEGORY_ICONS: Record<string, { icon: LucideIcon; label: string }> = {
  sparkles: { icon: Sparkles, label: 'Brilho' },
  scissors: { icon: Scissors, label: 'Tesoura' },
  paintbrush: { icon: Paintbrush, label: 'Pincel' },
  eye: { icon: Eye, label: 'Olhar' },
  brush: { icon: Brush, label: 'Escova' },
  palette: { icon: Palette, label: 'Paleta' },
  'flower-2': { icon: Flower2, label: 'Flor' },
  leaf: { icon: Leaf, label: 'Folha' },
  droplets: { icon: Droplets, label: 'Gotas' },
  hand: { icon: Hand, label: 'Mão' },
  footprints: { icon: Footprints, label: 'Pés' },
  smile: { icon: Smile, label: 'Sorriso' },
  heart: { icon: Heart, label: 'Coração' },
  crown: { icon: Crown, label: 'Coroa' },
  gem: { icon: Gem, label: 'Joia' },
  star: { icon: Star, label: 'Estrela' },
  sparkle: { icon: Sparkle, label: 'Estrela de brilho' },
  feather: { icon: Feather, label: 'Pena' },
  'spray-can': { icon: SprayCan, label: 'Spray' },
  wind: { icon: Wind, label: 'Secador' },
  bath: { icon: Bath, label: 'Banho' },
  sun: { icon: Sun, label: 'Sol' },
};

export function categoryIcon(name: string | null | undefined): LucideIcon {
  return CATEGORY_ICONS[name ?? '']?.icon ?? Sparkles;
}

/** Cores leves e pastel sugeridas para o círculo do ícone. */
export const PASTEL_COLORS = [
  { color: '#F0E9FC', label: 'Lilás' },
  { color: '#EEE8FA', label: 'Lavanda' },
  { color: '#F9EAF2', label: 'Rosa' },
  { color: '#FDE9E4', label: 'Coral claro' },
  { color: '#FFF3E4', label: 'Pêssego' },
  { color: '#FFF8DC', label: 'Amarelo-manteiga' },
  { color: '#EAF5E1', label: 'Verde-chá' },
  { color: '#E8F6F1', label: 'Menta' },
  { color: '#E6F2FB', label: 'Azul-céu' },
  { color: '#F3EFEA', label: 'Areia' },
] as const;

export const DEFAULT_CATEGORY_COLOR = '#F0E9FC';

/** Cor do desenho do ícone: o mesmo tom do fundo, mais escuro, para ficar legível. */
export function iconTint(hex: string | null | undefined) {
  const match = /^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i.exec(hex ?? '');
  if (!match) return '#7442BF';
  const [r, g, b] = match.slice(1).map((value) => parseInt(value, 16) / 255);
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const d = max - min;
  let h = 0;
  if (d) {
    if (max === r) h = ((g - b) / d) % 6;
    else if (max === g) h = (b - r) / d + 2;
    else h = (r - g) / d + 4;
  }
  h = Math.round(h * 60 + 360) % 360;
  // Tons quase cinza ficam com um pouco de cor para não sumir.
  const s = d ? 45 : 0;
  return `hsl(${h} ${s}% 38%)`;
}
