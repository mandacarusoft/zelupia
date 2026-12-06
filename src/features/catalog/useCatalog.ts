import { useEffect, useState } from 'react';
import { requireSupabase } from '../../lib/supabase';
import { friendlyError, reportError } from '../../lib/errors';
import type { Database } from '../../types/database';

export type Category = Database['public']['Tables']['categories']['Row'];
export type CatalogItem = Database['public']['Functions']['search_catalog']['Returns'][number];
type CatalogState = {
  items: CatalogItem[];
  categories: Category[];
  total: number;
  loading: boolean;
  error: string | null;
};
export function useCatalog(city: string, query: string, category: string, sort: string, page: number) {
  const [state, setState] = useState<CatalogState>({ items: [], categories: [], total: 0, loading: true, error: null });
  const [attempt, setAttempt] = useState(0);
  useEffect(() => {
    const controller = new AbortController();
    async function load() {
      setState((previous) => ({ ...previous, loading: true, error: null }));
      try {
        const client = requireSupabase();
        const [catalog, categories] = await Promise.all([
          client
            .rpc('search_catalog', {
              p_city: city,
              p_query: query,
              p_category: category,
              p_sort: sort,
              p_limit: 12,
              p_offset: page * 12,
            })
            .abortSignal(controller.signal),
          client
            .from('categories')
            .select('id,name,description,display_order,active,icon,color')
            .eq('active', true)
            .order('display_order')
            .limit(50)
            .abortSignal(controller.signal),
        ]);
        if (catalog.error || categories.error) throw catalog.error ?? categories.error;
        if (!controller.signal.aborted)
          setState({
            items: catalog.data ?? [],
            categories: categories.data ?? [],
            total: Number(catalog.data?.[0]?.total_count ?? 0),
            loading: false,
            error: null,
          });
      } catch (error) {
        if (controller.signal.aborted) return;
        reportError('Falha ao carregar o catálogo', error);
        setState({ items: [], categories: [], total: 0, loading: false, error: friendlyError(error) });
      }
    }
    void load();
    return () => controller.abort();
  }, [city, query, category, sort, page, attempt]);
  return { ...state, retry: () => setAttempt((previous) => previous + 1) };
}
