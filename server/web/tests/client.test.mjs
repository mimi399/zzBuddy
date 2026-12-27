import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { api } from '../.next/tests/api.js';
import { WSClient } from '../.next/tests/websocket.js';

beforeEach(() => {
  const data = new Map();
  globalThis.window = Object.assign(new EventTarget(), {
    location: new URL('https://example.test'),
    localStorage: {
      getItem: key => data.get(key) ?? null,
      setItem: (key, value) => data.set(key, value),
      removeItem: key => data.delete(key),
    },
  });
  api.setToken('first');
});

test('pet adoption uses the session and preserves the status of failed requests', async t => {
  const fetch = t.mock.method(globalThis, 'fetch', async () => Response.json(
    { success: false, error: 'Already adopted' }, { status: 409 },
  ));
  const result = await api.createPet('小布', 'fox');
  const [url, init] = fetch.mock.calls[0].arguments;
  assert.match(url, /\/pet$/);
  assert.equal(init.method, 'POST');
  assert.equal(init.headers.get('Authorization'), 'Bearer first');
  assert.deepEqual(JSON.parse(init.body), { name: '小布', species: 'fox' });
  assert.deepEqual(result, { success: false, status: 409, error: 'Already adopted' });
});

test('malformed data and non-success HTTP statuses cannot be treated as successful responses', async t => {
  const fetch = t.mock.method(globalThis, 'fetch', async () => new Response('null'));
  assert.equal((await api.getPet()).success, false);
  fetch.mock.mockImplementation(async () => Response.json({ success: true }, { status: 503 }));
  assert.equal((await api.getPet()).success, false);
  assert.equal(api.getToken(), 'first');
});

test('a stale 401 or delayed logout cannot clear the next session', async t => {
  t.mock.method(globalThis, 'fetch', async () => new Response('unauthorized', { status: 401 }));
  const pending = api.getMe();
  const logout = api.logout();
  assert.equal(api.getToken(), null);
  api.setToken('second');
  await Promise.all([pending, logout]);
  assert.equal(api.getToken(), 'second');
  await api.getMe();
  assert.equal(api.getToken(), null);
});

test('token changes propagate between tabs and blocked storage falls back to memory', () => {
  const tokens = [];
  const unsubscribe = api.subscribeToken(() => tokens.push(api.getToken()));
  window.localStorage.removeItem('auth_token');
  window.dispatchEvent(Object.assign(new Event('storage'), { key: 'auth_token' }));
  window.localStorage.setItem = () => { throw new Error('blocked'); };
  api.setToken('second');
  unsubscribe();
  api.setToken(null);
  assert.deepEqual(tokens, [null, 'second']);
});

test('replacing a connecting WebSocket ignores old close, open and message callbacks', async t => {
  const sockets = [];
  const previous = globalThis.WebSocket;
  t.after(() => { globalThis.WebSocket = previous; });
  globalThis.WebSocket = class {
    static OPEN = 1;
    constructor(url) {
      this.url = new URL(url);
      this.readyState = 0;
      sockets.push(this);
    }
    close() { this.readyState = 3; }
  };
  const client = new WSClient('wss://example.test/ws?region=local');
  t.after(() => client.disconnect());
  const events = [];
  for (const type of ['connected', 'disconnected', 'plaza:chat']) {
    client.on(type, event => events.push(event));
  }
  const pending = client.connect();
  assert.equal(client.connect(), pending);
  client.disconnect();
  await assert.rejects(pending, /disconnect/);
  api.setToken('next+/=');
  const connection = client.connect();
  const [old, current] = sockets;
  assert.equal(current.url.searchParams.get('region'), 'local');
  assert.equal(current.url.searchParams.get('token'), 'next+/=');
  current.readyState = WebSocket.OPEN;
  current.onopen();
  await connection;
  old.onopen();
  old.onmessage({ data: '{"type":"plaza:chat"}' });
  old.onclose({ code: 1000, reason: 'old socket' });
  current.onmessage({ data: '{"type":"plaza:chat"}' });
  assert.deepEqual(events, ['connected', 'plaza:chat']);
  assert.equal(client.getConnectionStatus(), true);
});
