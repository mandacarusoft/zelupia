import { Component, type ReactNode } from 'react';
import { reportError } from '../lib/errors';
export class ErrorBoundary extends Component<{ children: ReactNode }, { failed: boolean; detail: string }> {
  state = { failed: false, detail: '' };
  static getDerivedStateFromError(error: unknown) {
    return { failed: true, detail: error instanceof Error ? error.message : String(error) };
  }
  componentDidCatch(error: unknown) {
    reportError('Erro não tratado na interface', error);
  }
  render() {
    if (this.state.failed)
      return (
        <main className="future-page">
          <h1>Precisamos de um novo começo.</h1>
          <p>Não foi possível carregar esta tela. Confira se o ambiente local está configurado e tente novamente.</p>
          {/* Em desenvolvimento, mostra o erro real para facilitar o diagnóstico (nunca em produção). */}
          {import.meta.env.DEV && this.state.detail && <pre className="error-detail">{this.state.detail}</pre>}
          <button className="primary-button" onClick={() => window.location.reload()}>
            Recarregar a Zelupia
          </button>
        </main>
      );
    return this.props.children;
  }
}
