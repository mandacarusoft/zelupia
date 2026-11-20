import { useCallback, useEffect, useRef, useState } from 'react';

// A chave inclui identidade e recurso. Dados antigos nunca são exibidos sob nova
// identidade. Abort e contador descartam respostas obsoletas mesmo após mutações.
export function useRemote<T>(key: string, load: (signal: AbortSignal) => Promise<T>) {
  const loader = useRef(load);
  useEffect(() => {
    loader.current = load;
  });
  const [revision, setRevision] = useState(0);
  const [state, setState] = useState<{ key: string; data: T | null; loading: boolean; error: unknown }>({
    key: '',
    data: null,
    loading: true,
    error: null,
  });
  useEffect(() => {
    const controller = new AbortController();
    async function fetchData() {
      setState({ key, data: null, loading: true, error: null });
      try {
        const data = await loader.current(controller.signal);
        if (!controller.signal.aborted) setState({ key, data, loading: false, error: null });
      } catch (error) {
        if (!controller.signal.aborted) setState({ key, data: null, loading: false, error });
      }
    }
    void fetchData();
    return () => controller.abort();
  }, [key, revision]);
  const reload = useCallback(() => setRevision((previous) => previous + 1), []);
  return {
    data: state.key === key ? state.data : null,
    loading: state.key !== key || state.loading,
    error: state.key === key ? state.error : null,
    reload,
  };
}
