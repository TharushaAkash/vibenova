/**
 * VibeNova AI Proxy — Cloudflare Worker
 *
 * Securely proxies Gemini AI Lyrics & Multimodal Audio Song Search requests
 * without ever exposing `GEMINI_API_KEY` in the Android APK, Windows EXE,
 * or public GitHub repository.
 *
 * Required Cloudflare Encrypted Secret:
 *   GEMINI_API_KEY  (set via Dashboard -> Settings -> Variables & Secrets,
 *                    or `npx wrangler secret put GEMINI_API_KEY`)
 */

const ALLOWED_MODELS = [
  'gemini-3.1-flash-lite',
  'gemini-3-flash-preview',
  'gemini-3.6-flash',
];

const MAX_BODY_BYTES = 1_600_000; // ~1.6 MB (supports 8s 16kHz mono WAV + prompt)

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, X-VibeNova-Client',
};

function jsonResponse(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      ...CORS_HEADERS,
    },
  });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    if (request.method === 'GET' && (url.pathname === '/' || url.pathname === '/health')) {
      return jsonResponse({
        ok: true,
        service: 'vibenova-ai-proxy',
        keyConfigured: Boolean(env.GEMINI_API_KEY),
      });
    }

    if (request.method !== 'POST' || url.pathname !== '/gemini') {
      return jsonResponse({ error: 'Not found' }, 404);
    }

    if (!env.GEMINI_API_KEY) {
      return jsonResponse({ error: 'GEMINI_API_KEY secret is not configured' }, 500);
    }

    // Lightweight client verification header
    const clientHeader = request.headers.get('X-VibeNova-Client') || '';
    if (!clientHeader.toLowerCase().startsWith('vibenova')) {
      return jsonResponse({ error: 'Unauthorized client' }, 403);
    }

    const contentLength = Number(request.headers.get('Content-Length') || '0');
    if (contentLength > MAX_BODY_BYTES) {
      return jsonResponse({ error: 'Payload too large' }, 413);
    }

    let body;
    try {
      const raw = await request.text();
      if (raw.length > MAX_BODY_BYTES) {
        return jsonResponse({ error: 'Payload too large' }, 413);
      }
      body = JSON.parse(raw);
    } catch {
      return jsonResponse({ error: 'Invalid JSON body' }, 400);
    }

    if (!Array.isArray(body?.contents) || body.contents.length === 0) {
      return jsonResponse({ error: 'Missing contents array' }, 400);
    }

    // Build model try-order (requested allowlisted model first, then fallbacks)
    const requestedModel = typeof body.model === 'string' ? body.model.trim() : '';
    const modelsToTry = ALLOWED_MODELS.includes(requestedModel)
      ? [requestedModel, ...ALLOWED_MODELS.filter((m) => m !== requestedModel)]
      : ALLOWED_MODELS;

    const upstreamPayload = JSON.stringify({
      contents: body.contents,
      generationConfig: body.generationConfig || {
        temperature: 0.05,
        maxOutputTokens: 1536,
      },
    });

    let lastStatus = 502;
    for (const model of modelsToTry) {
      const endpoint =
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${encodeURIComponent(env.GEMINI_API_KEY)}`;
      try {
        const upstream = await fetch(endpoint, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: upstreamPayload,
        });
        lastStatus = upstream.status;
        if (upstream.ok) {
          const text = await upstream.text();
          return new Response(text, {
            status: 200,
            headers: {
              'Content-Type': 'application/json; charset=utf-8',
              'X-VibeNova-Model': model,
              ...CORS_HEADERS,
            },
          });
        }
      } catch {
        lastStatus = 504;
      }
    }

    return jsonResponse(
      { error: 'All upstream Gemini models unavailable', status: lastStatus },
      lastStatus >= 400 ? lastStatus : 502,
    );
  },
};
