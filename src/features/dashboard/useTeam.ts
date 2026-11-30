import { requireSupabase } from '../../lib/supabase';
import { useAuth } from '../auth/auth-context';
import { useRemote } from '../../lib/useRemote';

export type TeamMember = {
  user_id: string;
  display_name: string;
  email: string;
  permission: string;
  professional_id: string | null;
  professional_name: string | null;
  pending_password: boolean;
};

export function useTeam(spaceId: string, enabled: boolean) {
  const auth = useAuth();
  return useRemote(`team:${auth.session?.user.id}:${spaceId}:${enabled}`, async (signal) => {
    if (!enabled) return [] as TeamMember[];
    const result = await requireSupabase().rpc('team_members', { p_space: spaceId }).abortSignal(signal);
    if (result.error) throw result.error;
    return result.data as TeamMember[];
  });
}
