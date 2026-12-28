import assert from 'node:assert/strict';
import { afterEach, test } from 'node:test';
import worker from './index.js';

const PING_URL = 'https://hc.example/abc';
const realFetch = globalThis.fetch;
afterEach(() => { globalThis.fetch = realFetch; });

/** Podstawia odpowiedzi [game] i [ping]; zwraca adresy, o które zapytał Worker. */
async function run(game, ping = () => new Response('OK')) {
  const calls = [];
  globalThis.fetch = async (url, options) => {
    calls.push(url);
    assert.ok(options.signal, 'zapytanie bez limitu czasu');
    assert.equal(options.cache, 'no-store');
    return url === PING_URL ? ping() : game();
  };
  const error = await worker.scheduled({}, { PING_URL }).then(() => null, (e) => e);
  return { calls, error };
}

test('serwer odpowiada: zgłoszenie do healthchecks.io', async () => {
  const { calls, error } = await run(() => new Response('{}'));
  assert.equal(error, null);
  assert.deepEqual(calls, ['https://api.paperfighters.com/healthcheck', PING_URL]);
});

test('serwer nie działa: brak zgłoszenia', async () => {
  const broken = [
    () => new Response('', { status: 502 }),
    () => new Response(null, { status: 302, headers: { location: 'https://example.com' } }),
    () => { throw new TypeError('connection refused'); },
  ];
  for (const game of broken) {
    const { calls, error } = await run(game);
    assert.ok(error);
    assert.equal(calls.length, 1);
  }
});

test('odrzucone zgłoszenie to błąd, bez adresu PING_URL w treści', async () => {
  const { error } = await run(() => new Response('{}'), () => new Response('', { status: 404 }));
  assert.match(error.message, /404/);
  assert.ok(!error.message.includes(PING_URL));
});
