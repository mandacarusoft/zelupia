import { createContext, useContext } from 'react';

export type NotificationCounts = { customer: number; team: number };

export type NotificationsValue = {
  counts: NotificationCounts;
  /** Consulta de novo (depois de cancelar, remarcar ou marcar como visto). */
  refresh: () => void;
};

export const NotificationsContext = createContext<NotificationsValue>({
  counts: { customer: 0, team: 0 },
  refresh: () => undefined,
});

export function useNotifications() {
  return useContext(NotificationsContext);
}
