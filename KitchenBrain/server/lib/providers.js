// The app speaks one language, Claude's Messages API. This turns its request into the one the chosen company
// expects, and turns the answer back. A new model of these three companies needs no new app build.
// The OpenAI and Gemini parts have only been tried against stand-ins, never the real services.
import { provider } from './core.js';

const FALLBACK_BETA = 'server-side-fallback-2026-07-01';
const parts = (content) => (Array.isArray(content) ? content : [{ type: 'text', text: String(content ?? '') }]);

const MAKER = { claude: 'anthropic', openai: 'openai', gemini: 'google' };

/** Our model's name in Vercel's AI Gateway: "claude-sonnet-5-6" → "anthropic/claude-sonnet-5.6". */
export const gatewayName = (model) => `${MAKER[provider(model)]}/${model.replace(/-(\d+)-(\d+)$/, '-$1.$2')}`;

/** How this model can be paid for: its company's own key when there is one here, else the AI Gateway credit. Vercel
 *  gives every request to this server a short-lived pass for the gateway, so there is no key to keep. */
export function way(model, s, request) {
  if (s.keys[provider(model)]) return { kind: 'key' };
  const pass = request?.headers.get('x-vercel-oidc-token') || process.env.VERCEL_OIDC_TOKEN;
  return pass ? { kind: 'gateway', pass } : null;
}

/** { url, headers, body } for the company behind `model`. */
export function outgoing(body, { model, job, s, by = { kind: 'key' } }) {
  const company = provider(model);
  const effort = s.effort[job] ?? body.output_config?.effort ?? 'low';
  const schema = body.output_config?.format?.schema;
  const headers = { 'content-type': 'application/json' };

  if (by.kind === 'gateway') {
    // The gateway speaks Claude's language for every company's model.
    headers.authorization = `Bearer ${by.pass}`;
    headers['anthropic-version'] = '2023-06-01';
    const { fallbacks, ...rest } = body;
    const out = {
      ...rest, model: gatewayName(model), output_config: { ...body.output_config, effort },
      // The company itself, never a reseller, and only on terms where it keeps nothing.
      providerOptions: { gateway: { only: [MAKER[company]], zeroDataRetention: true } },
    };
    if (out.tools) out.tools = [{ type: 'web_search_20250305', name: 'web_search', max_uses: s.searches }];
    return { url: `${s.urls.gateway}/v1/messages`, headers, body: out };
  }

  if (company === 'claude') {
    const out = { ...body, model, output_config: { ...body.output_config, effort } };
    headers['x-api-key'] = s.keys.claude;
    headers['anthropic-version'] = '2026-10-21';
    if (model.includes('haiku')) delete out.fallbacks; // Haiku has no fallback on the server
    else { out.fallbacks = 'default'; headers['anthropic-beta'] = FALLBACK_BETA; }
    if (out.tools) out.tools = [{ type: 'web_search_20260318', name: 'web_search', max_uses: s.searches }];
    return { url: `${s.urls.claude}/v1/messages`, headers, body: out };
  }

  if (company === 'openai') {
    headers.authorization = `Bearer ${s.keys.openai}`;
    const messages = [{ role: 'system', content: body.system }, ...body.messages.map((m) => ({
      role: m.role,
      content: m.role === 'assistant' ? parts(m.content).map((p) => p.text ?? '').join('') : parts(m.content).map((p) => (p.type === 'image'
        ? { type: 'image_url', image_url: { url: `data:${p.source.media_type};base64,${p.source.data}`, detail: 'high' } }
        : { type: 'text', text: p.text ?? '' })),
    }))];
    const out = { model, messages, max_completion_tokens: body.max_tokens, reasoning_effort: effort, store: false };
    if (schema) out.response_format = { type: 'json_schema', json_schema: { name: 'answer', strict: true, schema } };
    return { url: `${s.urls.openai}/v1/chat/completions`, headers, body: out };
  }

  headers['x-goog-api-key'] = s.keys.gemini;
  const generationConfig = { maxOutputTokens: body.max_tokens, thinkingConfig: { thinkingLevel: 'LOW' } };
  if (schema) Object.assign(generationConfig, { responseMimeType: 'application/json', responseJsonSchema: schema });
  return {
    url: `${s.urls.gemini}/v1beta/models/${model}:generateContent`,
    headers,
    body: {
      systemInstruction: { parts: [{ text: body.system }] },
      contents: body.messages.map((m) => ({
        role: m.role === 'assistant' ? 'model' : 'user',
        parts: parts(m.content).map((p) => (p.type === 'image'
          ? { inlineData: { mimeType: p.source.media_type, data: p.source.data } }
          : { text: p.text ?? '' })),
      })),
      generationConfig,
    },
  };
}

/** An OpenAI or Gemini answer in Claude's shape. */
export function incoming(model, answer) {
  let text = ''; let stop = 'end_turn'; let usage = {};
  if (provider(model) === 'openai') {
    const choice = answer?.choices?.[0];
    text = choice?.message?.content ?? '';
    if (choice?.finish_reason === 'length') stop = 'max_tokens';
    if (choice?.finish_reason === 'content_filter' || choice?.message?.refusal) stop = 'refusal';
    const cached = answer?.usage?.prompt_tokens_details?.cached_tokens ?? 0;
    usage = { input_tokens: (answer?.usage?.prompt_tokens ?? 0) - cached, cache_read_input_tokens: cached, output_tokens: answer?.usage?.completion_tokens ?? 0 };
  } else {
    const candidate = answer?.candidates?.[0];
    text = (candidate?.content?.parts ?? []).filter((p) => !p.thought).map((p) => p.text ?? '').join('');
    if (candidate?.finishReason === 'MAX_TOKENS') stop = 'max_tokens';
    else if (answer?.promptFeedback?.blockReason || !['STOP', undefined].includes(candidate?.finishReason)) stop = 'refusal';
    const u = answer?.usageMetadata ?? {}; const cached = u.cachedContentTokenCount ?? 0;
    usage = { input_tokens: (u.promptTokenCount ?? 0) - cached, cache_read_input_tokens: cached, output_tokens: (u.candidatesTokenCount ?? 0) + (u.thoughtsTokenCount ?? 0) };
  }
  return { id: 'kb', type: 'message', role: 'assistant', model, content: [{ type: 'text', text }], stop_reason: stop, usage };
}

/** The same answer as Claude's stream events, for the one place in the app that reads a stream. */
export function asEvents(message) {
  const event = (type, data) => `event: ${type}\ndata: ${JSON.stringify({ type, ...data })}\n\n`;
  return event('message_start', { message: { ...message, content: [], stop_reason: null } })
    + event('content_block_start', { index: 0, content_block: { type: 'text', text: '' } })
    + event('content_block_delta', { index: 0, delta: { type: 'text_delta', text: message.content[0].text } })
    + event('content_block_stop', { index: 0 })
    + event('message_delta', { delta: { stop_reason: message.stop_reason }, usage: message.usage })
    + event('message_stop', {});
}
