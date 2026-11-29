import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import { useAuth } from '../auth/auth-context';
import type { BookingPaymentInfo } from '../../lib/payments';

/** PIX do espaço para o cliente (null quando o espaço não cobra pelo PIX). */
export function useBookingPayment(spaceId: string | null | undefined) {
  const auth = useAuth();
  return useRemote(`booking-payment:${auth.session?.user.id}:${spaceId}`, async (signal) => {
    if (!spaceId || !auth.session) return null;
    const result = await requireSupabase().rpc('booking_payment_info', { p_space: spaceId }).abortSignal(signal);
    if (result.error) throw result.error;
    return (result.data as unknown as BookingPaymentInfo | null) ?? null;
  });
}
