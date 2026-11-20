import { friendlyError } from '../lib/errors';
export function RemoteState({ loading, error, retry }: { loading: boolean; error: unknown; retry: () => void }) {
  if (loading)
    return (
      <div className="route-loading" role="status" aria-busy="true">
        <span className="loading-dot" /> Carregando seus dados…
      </div>
    );
  if (error)
    return (
      <div className="notice error" role="alert">
        {friendlyError(error)}{' '}
        <button className="text-button" onClick={retry}>
          Tentar novamente
        </button>
      </div>
    );
  return null;
}
