import { displayDate } from './dates';

export type AppNotification = {
  id: string;
  audience: string;
  kind: string;
  establishment_id: string | null;
  appointment_id: string | null;
  created_at: string;
  read_at: string | null;
  data: {
    service_name?: string | null;
    space_name?: string;
    space_slug?: string;
    timezone?: string;
    starts_at?: string;
    old_starts_at?: string;
    reason?: string | null;
    professional_name?: string;
    customer_name?: string;
    customer_phone?: string | null;
  };
};

/** Título e texto do aviso, para o cliente ou para a equipe do espaço. */
export function describeNotification(item: AppNotification) {
  const d = item.data;
  const tz = d.timezone || 'America/Fortaleza';
  const service = d.service_name || 'atendimento';
  const when = d.starts_at ? displayDate(d.starts_at, tz) : '';
  const before = d.old_starts_at ? displayDate(d.old_starts_at, tz) : '';
  if (item.audience === 'customer') {
    return item.kind === 'cancelled'
      ? {
          title: 'Seu horário foi cancelado pelo espaço',
          text: `${service} em ${d.space_name}, ${before || when}.`,
          reason: d.reason || '',
        }
      : {
          title: 'Seu horário foi remarcado pelo espaço',
          text: `${service} em ${d.space_name} passou de ${before} para ${when}.`,
          reason: '',
        };
  }
  return item.kind === 'cancelled'
    ? {
        title: `${d.customer_name} cancelou o horário`,
        text: `${service} com ${d.professional_name}, ${before || when}.`,
        reason: d.reason || '',
      }
    : {
        title: `${d.customer_name} remarcou o horário`,
        text: `${service} com ${d.professional_name}: de ${before} para ${when}.`,
        reason: '',
      };
}
