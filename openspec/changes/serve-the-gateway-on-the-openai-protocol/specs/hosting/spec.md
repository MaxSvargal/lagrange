## ADDED Requirements

### Requirement: `hosting/FR-1955` - the AI gateway answers an OpenAI client

The AI gateway SHALL serve `POST /v1/chat/completions` and
`POST /v1/embeddings` in the OpenAI request and reply shapes, under the
same token, admission, spending cap and metering as its own routes, so an
application with `OPENAI_BASE_URL` and `OPENAI_API_KEY` set uses an
ordinary OpenAI client.

#### Scenario: a streamed chat completion {#hosting/FR-1955/S1}
- **GIVEN** an admitted application token and a model answer faked to "hello"
- **WHEN** the application posts an OpenAI chat completion with `stream: true`
- **THEN** the reply is `data:` chunks whose deltas join to "hello", ending in `data: [DONE]`, and the call is metered once for the tenant

#### Scenario: a refused token {#hosting/FR-1955/S2}
- **GIVEN** a token the gateway does not admit
- **WHEN** the application posts an OpenAI embeddings request
- **THEN** the reply is status 401 with an OpenAI error object and no model is called
