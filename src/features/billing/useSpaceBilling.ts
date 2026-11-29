import { requireSupabase } from '../../lib/supabase';
import { useRemote } from '../../lib/useRemote';
import type { SpaceBilling, TrialOffer } from '../../lib/billing';

export function useSpaceBilling(spaceId: string | undefined, userId: string | undefined) {
  return useRemote(`space-billing:${userId}:${spaceId ?? ''}`, async (signal) => {
    if (!spaceId) return null;
    const result = await requireSupabase().rpc('space_billing', { p_space: spaceId }).abortSignal(signal);
    if (result.error) throw result.error;
    return result.data as unknown as SpaceBilling;
  });
}

/** Identificador do pagamento no PIX: ajuda a Zelupia a saber qual espaço pagou. */
export function pixTxid(spaceId: string) {
  return `ZEL${spaceId.replace(/-/g, '').slice(0, 20).toUpperCase()}`;
}

/** Oferta do teste grátis (dias e plano), usada nos textos de cadastro. */
export function useTrialOffer() {
  return useRemote('trial-offer', async (signal) => {
    const result = await requireSupabase().rpc('trial_offer').abortSignal(signal);
    if (result.error) throw result.error;
    return result.data as unknown as TrialOffer;
  });
}
