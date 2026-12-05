import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { BrowserRouter } from 'react-router-dom';
import { App } from './app/App';
import './styles.css';
import './dashboard.css';
import { AuthProvider } from './features/auth/AuthProvider';
import { ReauthProvider } from './features/auth/ReauthProvider';
import { NotificationsProvider } from './features/notifications/NotificationsProvider';
import { CustomerNotices } from './features/notifications/CustomerNotices';
import { ErrorBoundary } from './components/ErrorBoundary';
import { installFormValidation } from './lib/form-validation';

installFormValidation();

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <ErrorBoundary>
      <BrowserRouter>
        <AuthProvider>
          <ReauthProvider>
            <NotificationsProvider>
              <App />
              <CustomerNotices />
            </NotificationsProvider>
          </ReauthProvider>
        </AuthProvider>
      </BrowserRouter>
    </ErrorBoundary>
  </StrictMode>,
);
