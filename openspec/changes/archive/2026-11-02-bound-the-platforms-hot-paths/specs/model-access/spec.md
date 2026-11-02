## ADDED Requirements

### Requirement: `model-access/FR-060` — the `:api` loop caches its prompt

An `:api` request SHALL mark its stable prefix for the provider's prompt cache.

#### Scenario: the second turn of a loop {#model-access/FR-060/S1}
- **WHEN** a loop sends its second request
- **THEN** the request carries a cache breakpoint over the history already sent

### Requirement: `model-access/FR-061` — a transient refusal does not end the loop

An `:api` request SHALL retry a rate limit, an overload or a connection failure before its stream starts, and SHALL NOT retry once any of the stream has arrived.

#### Scenario: a 429 with a retry hint {#model-access/FR-061/S1}
- **WHEN** the provider answers 429 and then 200
- **THEN** the loop continues, having waited as the provider asked

#### Scenario: the stream breaks part way {#model-access/FR-061/S2}
- **WHEN** a stream fails after its first event
- **THEN** the invocation reports the failure and sends no second request

### Requirement: `model-access/FR-062` — an image a tool returns reaches the model

An `:api` tool result SHALL carry its image content to the model as images.

#### Scenario: a platform tool returns an image {#model-access/FR-062/S1}
- **WHEN** a platform tool returns text and an image
- **THEN** the next request's tool result holds both
