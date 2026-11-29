import { useEffect, useState } from 'react';

export function useDebounce(value: string) {
  const [result, setResult] = useState(value);
  useEffect(() => {
    const timeout = window.setTimeout(() => setResult(value), 250);
    return () => window.clearTimeout(timeout);
  }, [value]);
  return result;
}
