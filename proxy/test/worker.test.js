import assert from 'node:assert/strict';
import { before, test } from 'node:test';

import { UpstreamError } from '../src/errors.js';
import { createWorkerHandler, isWorkerOriginAllowed, parseAllowedOrigins } from '../src/worker.js';
import { createTestTokens } from './tokens.js';

let tokens;
let aliceToken;

before(async () => {
  tokens = await createTestTokens();
  aliceToken = await tokens.sign('alice');
});

const triageReply = JSON.stringify({
  category: 'Pothole',
  riskLevel: 'Medium',
  aiSummary: 'Deep crater in the right lane.',
  recommendedAction: 'Mark the crater and schedule a patch.',
});

const chatReply = JSON.stringify({
  reply: 'Watch out for the pothole nearby.',
  actions: [{ type: 'showOnMap', incidentId: 'inc-1' }],
});

function fakeGroq(reply) {
  const calls = [];
  return {
    calls,
    async complete(request) {
      calls.push(request);
      if (reply instanceof Error) throw reply;
      return reply;
    },
  };
}

function makeHandler(groq, { rateLimitPerMinute = 30, detourPerMinute = 6, allowedOrigins = [], osrm } = {}) {
  return createWorkerHandler({
    config: { rateLimitPerMinute, detourPerMinute },
    groq,
    osrm,
    verifyIdToken: tokens.verifyIdToken,
    allowedOrigins,
    log: () => {},
  });
}

function makeRequest(path, { method = 'POST', body, headers = {} } = {}) {
  const init = {
    method,
    headers: {
      ...(body !== undefined ? { 'content-type': 'application/json' } : {}),
      authorization: `Bearer ${aliceToken}`,
      ...headers,
    },
  };
  if (body !== undefined) {
    init.body = typeof body === 'string' ? body : JSON.stringify(body);
  }
  return new Request(`https://hazardradar-proxy.example.workers.dev${path}`, init);
}

test('parseAllowedOrigins trims and drops trailing slashes', () => {
  assert.deepEqual(
    parseAllowedOrigins(' https://hazardradarai.pages.dev/ , https://*.hazardradarai.pages.dev , '),
    ['https://hazardradarai.pages.dev', 'https://*.hazardradarai.pages.dev'],
  );
});

test('isWorkerOriginAllowed permits loopback, exact match, and single-label wildcard only', () => {
  const allowed = ['https://hazardradarai.pages.dev', 'https://*.hazardradarai.pages.dev'];
  assert.equal(isWorkerOriginAllowed('http://localhost:5000', allowed), true);
  assert.equal(isWorkerOriginAllowed('https://hazardradarai.pages.dev', allowed), true);
  assert.equal(isWorkerOriginAllowed('https://abc123.hazardradarai.pages.dev', allowed), true);
  assert.equal(isWorkerOriginAllowed('https://a.b.hazardradarai.pages.dev', allowed), false);
  assert.equal(isWorkerOriginAllowed('https://evil.example', allowed), false);
  assert.equal(isWorkerOriginAllowed(null, allowed), false);
});

test('worker /health responds without a token', async () => {
  const handle = makeHandler(fakeGroq(triageReply));
  const response = await handle(new Request('https://hazardradar-proxy.example.workers.dev/health'));
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { status: 'ok' });
});

test('worker CORS preflight succeeds for allowed Cloudflare Pages origin and blocks unknown origins', async () => {
  const handle = makeHandler(fakeGroq(triageReply), {
    allowedOrigins: ['https://hazardradarai.pages.dev'],
  });

  const allowed = await handle(
    new Request('https://hazardradar-proxy.example.workers.dev/chat', {
      method: 'OPTIONS',
      headers: { Origin: 'https://hazardradarai.pages.dev' },
    }),
  );
  assert.equal(allowed.status, 204);
  assert.equal(allowed.headers.get('access-control-allow-origin'), 'https://hazardradarai.pages.dev');

  const blocked = await handle(
    new Request('https://hazardradar-proxy.example.workers.dev/chat', {
      method: 'OPTIONS',
      headers: { Origin: 'https://evil.example' },
    }),
  );
  assert.equal(blocked.status, 401);
  assert.equal(blocked.headers.get('access-control-allow-origin'), null);
});

test('worker rejects missing or invalid ID tokens before calling Groq', async () => {
  const groq = fakeGroq(triageReply);
  const handle = makeHandler(groq);

  const response = await handle(makeRequest('/triage', { body: { note: 'flood' }, headers: { authorization: '' } }));
  assert.equal(response.status, 401);
  assert.equal(groq.calls.length, 0);
});

test('worker handles /triage and /chat with valid ID token and CORS header', async () => {
  const triageHandler = makeHandler(fakeGroq(triageReply), {
    allowedOrigins: ['https://hazardradarai.pages.dev'],
  });
  const triageRes = await triageHandler(
    makeRequest('/triage', {
      body: { note: 'Deep pothole near highway' },
      headers: { Origin: 'https://hazardradarai.pages.dev' },
    }),
  );
  assert.equal(triageRes.status, 200);
  assert.equal(triageRes.headers.get('access-control-allow-origin'), 'https://hazardradarai.pages.dev');
  assert.equal((await triageRes.json()).category, 'Pothole');

  const chatHandler = makeHandler(fakeGroq(chatReply));
  const chatRes = await chatHandler(
    makeRequest('/chat', {
      body: {
        message: 'Is it safe?',
        incidents: [{ id: 'inc-1', category: 'Pothole', riskLevel: 'Medium', status: 'ACTIVE', aiSummary: 'Hole' }],
      },
    }),
  );
  assert.equal(chatRes.status, 200);
  assert.deepEqual(await chatRes.json(), {
    reply: 'Watch out for the pothole nearby.',
    actions: [{ type: 'showOnMap', incidentId: 'inc-1' }],
  });
});

test('worker enforces 16kb body limit and invalid JSON errors', async () => {
  const handle = makeHandler(fakeGroq(triageReply));

  const tooLarge = await handle(makeRequest('/triage', { body: JSON.stringify({ note: 'a'.repeat(17_000) }) }));
  assert.equal(tooLarge.status, 413);

  const badJson = await handle(makeRequest('/triage', { body: '{not json' }));
  assert.equal(badJson.status, 400);
});

test('worker enforces per-user rate limit and hides upstream errors cleanly', async () => {
  const handle = makeHandler(fakeGroq(triageReply), { rateLimitPerMinute: 1 });
  assert.equal((await handle(makeRequest('/triage', { body: { note: 'first' } }))).status, 200);
  assert.equal((await handle(makeRequest('/triage', { body: { note: 'second' } }))).status, 429);

  const failing = makeHandler(fakeGroq(new UpstreamError('AI service timed out', 504)));
  const res = await failing(makeRequest('/triage', { body: { note: 'flood' } }));
  assert.equal(res.status, 504);
  assert.deepEqual(await res.json(), { error: 'AI service timed out' });
});
