## ADDED Requirements

### Requirement: `verification/FR-906` — a browser act waits for the server to acknowledge it

In `:test`, the shell's sandbox stage SHALL count every LiveView event the
server handles. It SHALL push the count to the client in the reply to that
event. A journey's browser act SHALL wait until the page shows a count above
the one it had before the act, through the browser driver's own wait
(`verification/FR-063`). This SHALL happen before any expectation that
follows the act runs. The test kit SHALL expose the same wait as a public
helper that takes a session and an act, for browser tests outside a journey.
An act given `ack: false` SHALL NOT wait. Outside `:test`, the stage SHALL
NOT count or push.

#### Scenario: an expectation runs after the server handled the click {#verification/FR-906/S1}
- **GIVEN** a journey that clicks a button whose handler sets a dirty mark, and a page that already shows a dirty-mark selector before the click
- **WHEN** the journey's act runs
- **THEN** the act returns only after the server's reply to the click, and the expectation that follows sees the handler's result

#### Scenario: a plain browser test uses the helper {#verification/FR-906/S2}
- **GIVEN** a PhoenixTest Playwright test that wraps a click in the kit's ack helper
- **WHEN** the click's event is handled
- **THEN** the helper returns, and it never returns before the server's reply

#### Scenario: a production build pushes nothing {#verification/FR-906/S3}
- **WHEN** the shell's hooks are compiled for `:prod`
- **THEN** the sandbox stage holds no ack hook

### Requirement: `verification/FR-907` — a journey expectation that held before its act is refused

The journey runner SHALL record, before each act, which selectors of the
`shows:` expectations that follow the act already matched the page. A
`shows:` whose selector matched before its act SHALL fail. The failure SHALL
name the selector, and SHALL point to a selector that only the new state
has, or to a `hides:` on the old state.

#### Scenario: a selector already in the page is refused {#verification/FR-907/S1}
- **GIVEN** a journey whose act is a click, followed by `shows: {:part, "code-unsaved"}`, on a page that already renders `code-unsaved`
- **WHEN** the journey runs
- **THEN** it fails naming `code-unsaved` and that the selector matched before the act

#### Scenario: a selector the act adds passes {#verification/FR-907/S2}
- **GIVEN** the same act followed by a `shows:` that only appears after the click
- **WHEN** the journey runs
- **THEN** the expectation passes
