## Why

A generated application reaches models only through the platform's AI
gateway, which speaks its own protocol: `POST /chat` takes an Anthropic
Messages body and streams `text`, `done` and `error` events, and
`POST /embeddings` answers `{"embeddings": ...}`
(`packages/lagrange_hosting/lib/lagrange/hosting/web/ai_gateway.ex:17-72`).
Axonn's `run-simple-projects-on-the-platform` (task 3.13, design D8) puts
the hosting contract on standard names, so a plain application, and an
exported one, uses an ordinary OpenAI client with `OPENAI_BASE_URL` and
`OPENAI_API_KEY`. No such client can call the gateway today.

## What Changes

- The gateway also serves `POST /v1/chat/completions` and
  `POST /v1/embeddings` in the OpenAI shape: the request body and the
  reply are translated to and from the gateway's own calls, and
  `stream: true` answers OpenAI's `data:` chunks ending in `data: [DONE]`.
- The same bearer token, admission, spending cap and metering apply; a
  refusal answers OpenAI's error object with the matching status.
- The existing `/chat` and `/embeddings` stay as they are.

## Consumers

- Axonn: generated applications on standard names (`run-simple-projects-on-the-platform` 3.13).
- Any tenant application, through `OPENAI_BASE_URL` set by the hosting contract.

Cost: about 150-250 lines in `lagrange_hosting`.
Escape hatch: an application keeps the gateway's own `/chat` and `/embeddings`.

## Impact

`packages/lagrange_hosting/lib/lagrange/hosting/web/ai_gateway.ex`, a
translation module beside it, and a new test.
