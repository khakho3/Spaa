import { createClient, isAuthSessionMissingError } from '@supabase/supabase-js';

export interface AuthenticatedPlayer {
  id: string;
  /** Shown to people at the same table. */
  name: string;
  /** Safe to show strangers on the leaderboard; null when only an email is known. */
  publicName: string | null;
}

/** A sign-in problem whose message is written for the player to read. */
export class AuthError extends Error {}

export type Authenticate = (accessToken: string) => Promise<AuthenticatedPlayer>;

const MAX_NAME_LENGTH = 32;

/** Checks bearer tokens with Supabase Auth; identity never comes from a game payload. */
export function createSupabaseAuthenticator(url: string, key: string): Authenticate {
  const supabase = createClient(url, key, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  return async (accessToken) => {
    const { data, error } = await supabase.auth.getUser(accessToken);
    if (error) {
      console.warn('[auth] Supabase rejected a game connection token.', {
        status: error.status,
        code: error.code,
      });
      // Supabase answers 403 to a player's expired sign-in, and 401 to a wrong server key.
      if (error.status === 403 || isAuthSessionMissingError(error)) {
        throw new AuthError('Your sign-in session was rejected. Sign out, then sign in again.');
      }
      if (error.status === 401) {
        throw new AuthError('Supabase rejected the game server key. Check backend/.env.');
      }
      if (error.status === 429 || (error.status !== undefined && error.status >= 500)) {
        throw new AuthError(
          'Supabase sign-in verification is temporarily unavailable. Try again shortly.',
        );
      }
      throw new AuthError('The game server could not reach Supabase to verify your sign-in.');
    }
    if (!data.user) {
      console.warn('[auth] Supabase returned no user for a game connection token.');
      throw new AuthError('Your session is invalid. Sign in again.');
    }
    return {
      id: data.user.id,
      ...playerNames(data.user.user_metadata ?? {}, data.user.email),
    };
  };
}

/**
 * Table mates see the account's name. The leaderboard is wider, so it only gets
 * a chosen display name or a first name: never a Google full name or an email.
 */
export function playerNames(
  metadata: Record<string, unknown>,
  email: string | undefined,
): Pick<AuthenticatedPlayer, 'name' | 'publicName'> {
  const displayName = text(metadata.display_name);
  const fullName = text(metadata.full_name) ?? text(metadata.name);
  const publicName = displayName ?? fullName?.split(/\s+/)[0] ?? null;
  return {
    name: (displayName ?? fullName ?? (email?.split('@')[0] || 'Spa player')).slice(0, MAX_NAME_LENGTH),
    publicName: publicName === null || publicName.includes('@')
      ? null
      : publicName.slice(0, MAX_NAME_LENGTH),
  };
}

function text(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}
