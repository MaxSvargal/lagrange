## ADDED Requirements

### Requirement: `verification/FR-906` — a browser interaction that pushes an event waits until the server handled it and the page took the reply

In `:test`, the web test kit SHALL attach a telemetry handler to the stop of
LiveView and LiveComponent `handle_event`. The handler SHALL send each
handled event to the test that the LiveView runs as. A page listener SHALL
count the replies the LiveView socket receives for pushed events.

Before a browser interaction, the journey runner SHALL read that count and
check whether the target, or the form that holds it, carries a
`phx-click`, `phx-change` or `phx-submit` binding. After an interaction with
such a target, the runner SHALL wait for two things before it goes on:

- the handler's message for that event
- a page count different from the one it read before

When the handled event redirected or navigated, the runner SHALL instead
wait for the next page's LiveView to connect.

The kit SHALL expose the same wait as a public helper that takes a session
and an interaction. A path visit, and the session given to an `:act`
context, SHALL wait for the LiveView to connect. An interaction given
`ack: false` SHALL NOT wait.

#### Scenario: an expectation runs after the server handled the click {#verification/FR-906/S1}
- **GIVEN** a journey that clicks a button whose handler sets a dirty mark, on a page that already shows a dirty-mark selector before the click
- **WHEN** the journey's act runs
- **THEN** the act returns only after the server's reply to the click reached the page, and the expectation that follows sees the handler's result

#### Scenario: an event targeted at a component is waited on {#verification/FR-906/S2}
- **GIVEN** a form with `phx-target={@myself}` inside a LiveComponent, and a journey act that submits it
- **WHEN** the act runs
- **THEN** the runner waits for the component's handled-event message and for the page count to change, and does not time out

#### Scenario: several events in one act do not stall the wait {#verification/FR-906/S3}
- **GIVEN** an act that fills two `phx-change` fields and then clicks a `phx-click` button
- **WHEN** the act runs
- **THEN** each interaction waits on its own before-count, and the act completes

#### Scenario: a link with no binding does not wait for an ack {#verification/FR-906/S4}
- **GIVEN** an act that clicks a plain navigation link
- **WHEN** the act runs
- **THEN** the runner waits for the next page to connect, and does not wait for an event ack

#### Scenario: a plain browser test uses the helper {#verification/FR-906/S5}
- **GIVEN** a PhoenixTest Playwright test that wraps a click in the kit's ack helper
- **WHEN** the click's event is handled
- **THEN** the helper returns, and it never returns before the server's reply reached the page

### Requirement: `verification/FR-907` — a journey expectation that was already visible before its act is refused

Before each act, the journey runner SHALL check which `shows:` selectors of
the expectations up to the next act are already visible on the page. It
SHALL use the same visibility rule as `assert_has`. A `shows:` whose
selector was visible before its act SHALL fail. The failure SHALL name the
selector, and SHALL point to a selector that only the new state has, to a
`hides:` on the old state, or to `stays:` when the expectation is that the
element remains. A `stays:` expectation SHALL assert that the element is
visible after the act, and SHALL NOT be checked before it.

#### Scenario: a visible selector already in the page is refused {#verification/FR-907/S1}
- **GIVEN** a journey whose act is a click, followed by `shows: {:part, "code-unsaved"}`, on a page that already shows `code-unsaved`
- **WHEN** the journey runs
- **THEN** it fails naming `code-unsaved` and that the selector was visible before the act

#### Scenario: a hidden element that the act reveals passes {#verification/FR-907/S2}
- **GIVEN** the same act, where `code-unsaved` is in the DOM but hidden before the click and visible after it
- **WHEN** the journey runs
- **THEN** the expectation passes

#### Scenario: stays is not checked before the act {#verification/FR-907/S3}
- **GIVEN** the same act followed by `stays: {:part, "toolbar"}`, which is visible before and after the click
- **WHEN** the journey runs
- **THEN** the expectation passes
