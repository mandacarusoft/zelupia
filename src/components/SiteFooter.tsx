import { Link } from 'react-router-dom';

export function SiteFooter({ isAdmin }: { isAdmin: boolean }) {
  return (
    <footer className="site-footer">
      <span>
        Zelupia<span className="footer-dot">.</span>
        <small>Cuidar de você faz bem.</small>
      </span>
      <div className="footer-links">
        <Link to="/painel">Painel do espaço</Link>
        <Link to="/termos">Termos de Uso</Link>
        <Link to="/privacidade">Privacidade</Link>
        {isAdmin && <Link to="/admin">Administração</Link>}
        <small>© {new Date().getFullYear()} Zelupia</small>
      </div>
    </footer>
  );
}
