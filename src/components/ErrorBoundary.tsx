import { Component, type ReactNode } from 'react';
import { reportError } from '../lib/errors';
export class ErrorBoundary extends Component<{ children: ReactNode }, { failed: boolean }> {
  state = { failed: false };
  static getDerivedStateFromError() {
    return { failed: true };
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
          <button className="primary-button" onClick={() => window.location.reload()}>
            Recarregar a Zelupia
          </button>
        </main>
      );
    return this.props.children;
  }
}
