import assert from 'node:assert/strict';
import { createServer, type Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import { after, before, describe, test } from 'node:test';

import { createSupabaseAuthenticator, type Authenticate } from '../src/auth/supabase_auth.js';

/** What Supabase answers, by the token it is asked about. */
const answers: Record<string, [status: number, body: object]> = {
  good: [200, { id: 'player-1', email: 'ama@example.test', user_metadata: { display_name: 'Ama' } }],
  expired: [403, { code: 403, error_code: 'bad_jwt', msg: 'invalid JWT: token is expired' }],
  signedOut: [403, { code: 403, error_code: 'session_not_found', msg: 'Session not found' }],
  wrongServerKey: [401, { message: 'Invalid API key' }],
  overloaded: [429, { code: 429, error_code: 'over_request_rate_limit', msg: 'Too many requests' }],
};

describe('checking a sign-in with Supabase', () => {
  let supabase: Server;
  let authenticate: Authenticate;
  const warn = console.warn;

  before(async () => {
    console.warn = () => {};
    supabase = createServer((request, response) => {
      const [status, body] = answers[request.headers.authorization?.replace('Bearer ', '') ?? ''] ?? [500, {}];
      response.writeHead(status, { 'content-type': 'application/json' });
      response.end(JSON.stringify(body));
    });
    await new Promise<void>((ready) => supabase.listen(0, '127.0.0.1', ready));
    const { port } = supabase.address() as AddressInfo;
    authenticate = createSupabaseAuthenticator(`http://127.0.0.1:${port}`, 'test-key');
  });

  after(() => {
    console.warn = warn;
    supabase.close();
  });

  test('a valid sign-in gives the player', async () => {
    assert.deepEqual(await authenticate('good'), { id: 'player-1', name: 'Ama', publicName: 'Ama' });
  });

  test('a player whose sign-in ended is told to sign in again, not about the server', async () => {
    for (const token of ['expired', 'signedOut']) {
      await assert.rejects(authenticate(token), /sign in again/i, token);
    }
  });

  test('only a wrong server key is blamed on the server', async () => {
    await assert.rejects(authenticate('wrongServerKey'), /game server key/);
  });

  test('a busy Supabase asks the player to wait', async () => {
    await assert.rejects(authenticate('overloaded'), /temporarily unavailable/);
  });
});
