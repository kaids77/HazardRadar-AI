import { buildChatMessages, parseChatResult, validateChatRequest } from './chat.js';
import { loadConfig } from './config.js';
import { isAllowedOrigin as isLoopbackOrigin } from './cors.js';
import { createOsrmClient, findSafeRoute, toDetourResponse, validateDetourRequest } from './detour.js';
import { UpstreamError, ValidationError } from './errors.js';
import { createGroqClient } from './groqClient.js';
import { createIdTokenVerifier } from './idToken.js';
import { buildTriageMessages, parseTriageResult, validateNote } from './triage.js';

const MAX_BODY_BYTES = 16 * 1024;
const BEARER_PATTERN = /^Bearer ([A-Za-z0-9._-]{20,4096})$/;
const encoder = new TextEncoder();

class BodyError extends Error {
  constructor(message, status) {
    super(message);
    this.name = 'BodyError';
    this.status = status;
  }
}

/** Parses comma-separated ALLOWED_ORIGINS into normalized origin patterns. */
export function parseAllowedOrigins(raw) {
  if (typeof raw !== 'string') return [];
  return raw
    .split(',')
    .map((entry) => entry.trim().replace(/\/+$/, ''))
    .filter((entry) => entry.length > 0);
}

/**
 * Checks whether a browser Origin header is permitted.
 * Loopback origins are always allowed for local development; production origins
 * come from ALLOWED_ORIGINS (exact match or single-label wildcard like
 * `https://*.hazardradarai.pages.dev`).
 */
export function isWorkerOriginAllowed(origin, allowedOrigins = []) {
  if (typeof origin !== 'string' || origin.length === 0) return false;
  if (isLoopbackOrigin(origin)) return true;

  for (const pattern of allowedOrigins) {
    if (pattern === origin) return true;
    const wildcardIndex = pattern.indexOf('://*.');
    if (wildcardIndex !== -1) {
      const scheme = pattern.slice(0, wildcardIndex);
      const suffix = pattern.slice(wildcardIndex + 4); // includes leading dot
      const escaped = suffix.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
      const regex = new RegExp(`^${scheme}:\\/\\/[a-z0-9-]+${escaped}$`, 'i');
      if (regex.test(origin)) return true;
    }
  }
  return false;
}

function createRateLimiter({ limit, windowMs = 60_000, now = Date.now }) {
  const windows = new Map();
  return function check(uid) {
    const time = now();
    let entry = windows.get(uid);
    if (!entry || time - entry.start >= windowMs) {
      entry = { start: time, count: 0 };
      windows.set(uid, entry);
    }
    entry.count += 1;

    if (windows.size > 10_000) {
      for (const [key, value] of windows) {
        if (time - value.start >= windowMs) windows.delete(key);
      }
    }

    if (entry.count > limit) {
      return { allowed: false, retryAfter: Math.ceil((entry.start + windowMs - time) / 1000) };
    }
    return { allowed: true, retryAfter: 0 };
  };
}

async function readJsonBody(request) {
  const declaredLength = Number(request.headers.get('content-length'));
  if (Number.isFinite(declaredLength) && declaredLength > MAX_BODY_BYTES) {
    throw new BodyError('request body is too large', 413);
  }

  const text = await request.text();
  if (encoder.encode(text).byteLength > MAX_BODY_BYTES) {
    throw new BodyError('request body is too large', 413);
  }

  try {
    return JSON.parse(text);
  } catch {
    throw new BodyError('request body is not valid JSON', 400);
  }
}

/**
 * Builds the Fetch API handler for Cloudflare Workers.
 * Dependencies are injected so tests can supply fakes, mirroring createApp.
 */
export function createWorkerHandler({
  config,
  groq,
  osrm,
  verifyIdToken,
  allowedOrigins = [],
  now = Date.now,
  log = console.log,
}) {
  const generalLimit = createRateLimiter({ limit: config.rateLimitPerMinute, now });
  const detourLimit = createRateLimiter({ limit: config.detourPerMinute ?? 6, now });

  return async function handle(request) {
    const started = performance.now();
    const url = new URL(request.url);
    const origin = request.headers.get('origin');
    const originAllowed = isWorkerOriginAllowed(origin, allowedOrigins);

    const buildHeaders = (extra = {}) => {
      const headers = new Headers(extra);
      if (origin !== null) headers.set('Vary', 'Origin');
      if (originAllowed) headers.set('Access-Control-Allow-Origin', origin);
      return headers;
    };

    const json = (status, payload, extra = {}) =>
      new Response(JSON.stringify(payload), {
        status,
        headers: buildHeaders({ 'content-type': 'application/json; charset=utf-8', ...extra }),
      });

    let response;
    try {
      if (request.method === 'OPTIONS' && originAllowed) {
        response = new Response(null, {
          status: 204,
          headers: buildHeaders({
            'Access-Control-Allow-Methods': 'GET, POST',
            'Access-Control-Allow-Headers': 'content-type, authorization',
            'Access-Control-Max-Age': '600',
          }),
        });
      } else if (request.method === 'GET' && url.pathname === '/health') {
        response = json(200, { status: 'ok' });
      } else {
        const authHeader = request.headers.get('authorization') ?? '';
        const match = BEARER_PATTERN.exec(authHeader);
        if (!match) {
          response = json(401, { error: 'unauthorized' });
        } else {
          let uid;
          try {
            uid = await verifyIdToken(match[1]);
          } catch {
            uid = null;
          }

          if (!uid) {
            response = json(401, { error: 'unauthorized' });
          } else {
            const rate = generalLimit(uid);
            if (!rate.allowed) {
              response = json(429, { error: 'too many requests' }, { 'Retry-After': String(rate.retryAfter) });
            } else if (request.method === 'POST' && url.pathname === '/triage') {
              const body = await readJsonBody(request);
              const note = validateNote(body?.note);
              const raw = await groq.complete({
                messages: buildTriageMessages(note),
                jsonMode: true,
                maxTokens: 1024,
              });
              response = json(200, parseTriageResult(raw));
            } else if (request.method === 'POST' && url.pathname === '/chat') {
              const body = await readJsonBody(request);
              const chatRequest = validateChatRequest(body);
              const raw = await groq.complete({
                messages: buildChatMessages(chatRequest),
                jsonMode: true,
                maxTokens: 1024,
              });
              response = json(
                200,
                parseChatResult(raw, chatRequest.incidents.map((incident) => incident.id)),
              );
            } else if (osrm && request.method === 'POST' && url.pathname === '/detour') {
              const detourRate = detourLimit(uid);
              if (!detourRate.allowed) {
                response = json(
                  429,
                  { error: 'too many requests' },
                  { 'Retry-After': String(detourRate.retryAfter) },
                );
              } else {
                const body = await readJsonBody(request);
                const { from, to, hazards } = validateDetourRequest(body);
                const choice = await findSafeRoute({ osrm, from, to, hazards });
                if (!choice) throw new UpstreamError('no walking route found', 502);
                response = json(200, toDetourResponse(choice, choice.alternatives, choice.direct));
              }
            } else {
              response = json(404, { error: 'not found' });
            }
          }
        }
      }
    } catch (error) {
      if (error instanceof ValidationError || error instanceof UpstreamError || error instanceof BodyError) {
        response = json(error.status, { error: error.message });
      } else {
        log(`unhandled error: ${error?.name ?? 'Error'}`);
        response = json(500, { error: 'internal error' });
      }
    }

    const ms = Math.round(performance.now() - started);
    log(`${request.method} ${url.pathname} ${response.status} ${ms}ms`);
    return response;
  };
}

let cachedKey = null;
let cachedHandler = null;

function getHandler(env) {
  const config = loadConfig(env);
  const allowedOrigins = parseAllowedOrigins(env.ALLOWED_ORIGINS);
  const key = JSON.stringify([
    config.firebaseProjectId,
    config.groqModel,
    config.groqTimeoutMs,
    config.rateLimitPerMinute,
    config.detourPerMinute,
    config.osrmBaseUrl,
    allowedOrigins,
    config.groqApiKey.length,
  ]);

  if (cachedHandler && cachedKey === key) return cachedHandler;

  const groq = createGroqClient({
    apiKey: config.groqApiKey,
    model: config.groqModel,
    timeoutMs: config.groqTimeoutMs,
  });
  const osrm = createOsrmClient({ baseUrl: config.osrmBaseUrl });
  const verifyIdToken = createIdTokenVerifier({ projectId: config.firebaseProjectId });

  cachedKey = key;
  cachedHandler = createWorkerHandler({ config, groq, osrm, verifyIdToken, allowedOrigins });
  return cachedHandler;
}

export default {
  async fetch(request, env) {
    return getHandler(env)(request);
  },
};
