import { createElement } from 'react';
import type { LucideProps } from 'lucide-react';
import { categoryIcon } from '../lib/category-style';

/** Ícone escolhido para a categoria (cai no "brilho" quando o nome não é conhecido). */
export function CategoryIcon({ name, ...props }: { name: string | null | undefined } & LucideProps) {
  return createElement(categoryIcon(name), props);
}
