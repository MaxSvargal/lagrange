## ADDED Requirements

### Requirement: `verification/FR-1019` — a browser interaction that pushes an event waits until the server handled it and the page took the reply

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
`ack: false` SHALL NOT wait. An interaction given `expect: :event` SHALL
wait as a bound one does, for an event that a JS hook pushes, including one
it pushes after a debounce.

#### Scenario: an expectation runs after the server handled the click {#verification/FR-1019/S1}
- **GIVEN** a journey that clicks a button whose handler sets a dirty mark, on a page that already shows a dirty-mark selector before the click
- **WHEN** the journey's act runs
- **THEN** the act returns only after the server's reply to the click reached the page, and the expectation that follows sees the handler's result

#### Scenario: an event targeted at a component is waited on {#verification/FR-1019/S2}
- **GIVEN** a form with `phx-target={@myself}` inside a LiveComponent, and a journey act that submits it
- **WHEN** the act runs
- **THEN** the runner waits for the component's handled-event message and for the page count to change, and does not time out

#### Scenario: several events in one act do not stall the wait {#verification/FR-1019/S3}
- **GIVEN** an act that fills two `phx-change` fields and then clicks a `phx-click` button
- **WHEN** the act runs
- **THEN** each interaction waits on its own before-count, and the act completes

#### Scenario: a link with no binding does not wait for an ack {#verification/FR-1019/S4}
- **GIVEN** an act that clicks a plain navigation link
- **WHEN** the act runs
- **THEN** the runner waits for the next page to connect, and does not wait for an event ack

#### Scenario: a plain browser test uses the helper {#verification/FR-1019/S5}
- **GIVEN** a PhoenixTest Playwright test that wraps a click in the kit's ack helper
- **WHEN** the click's event is handled
- **THEN** the helper returns, and it never returns before the server's reply reached the page

#### Scenario: a debounced hook push is waited on when the act expects it {#verification/FR-1019/S6}
- **GIVEN** an editor whose JS hook pushes its content 300 ms after the last keystroke, and an act that types into it with `expect: :event`
- **WHEN** the act runs
- **THEN** the act returns only after the hook's event was handled and its reply reached the page

### Requirement: `verification/FR-1108` — a journey expectation that was already visible before its act is refused

Before each act, the journey runner SHALL check which `shows:` selectors of
the expectations up to the next act are already visible on the page. It
SHALL use the same visibility rule as `assert_has`. A `shows:` whose
selector was visible before its act SHALL fail. The failure SHALL name the
selector, and SHALL point to a selector that only the new state has, to a
`hides:` on the old state, or to `stays:` when the expectation is that the
element remains. A `stays:` expectation SHALL assert that the element is
visible after the act, and SHALL NOT be checked before it.

#### Scenario: a visible selector already in the page is refused {#verification/FR-1108/S1}
- **GIVEN** a journey whose act is a click, followed by `shows: {:part, "code-unsaved"}`, on a page that already shows `code-unsaved`
- **WHEN** the journey runs
- **THEN** it fails naming `code-unsaved` and that the selector was visible before the act

#### Scenario: a hidden element that the act reveals passes {#verification/FR-1108/S2}
- **GIVEN** the same act, where `code-unsaved` is in the DOM but hidden before the click and visible after it
- **WHEN** the journey runs
- **THEN** the expectation passes

#### Scenario: stays is not checked before the act {#verification/FR-1108/S3}
- **GIVEN** the same act followed by `stays: {:part, "toolbar"}`, which is visible before and after the click
- **WHEN** the journey runs
- **THEN** the expectation passes

### Requirement: `verification/FR-1109` — a browser test whose page floods the console fails fast, and pages run without motion

The web test kit SHALL count, per test, the error-level console messages
and page errors of every page the test opens. When a test's count passes
its budget (default 100, set by a `console_errors:` tag), the journey runner
and the ack helper SHALL fail the test at its next interaction or wait,
naming the most frequent message and its count. A test SHALL fail the same
way at its end. The browser contexts the kit opens SHALL request reduced
motion unless a journey's browser options say otherwise.

#### Scenario: a hook that re-pushes while disconnected fails the test fast {#verification/FR-1109/S1}
- **GIVEN** a page whose hook pushes in a loop while its LiveView is disconnected, logging an error each time
- **WHEN** a journey runs its next act on that page
- **THEN** the journey fails at that act, naming the repeated message and its count, before the step's timeout

#### Scenario: a few console errors stay under the budget {#verification/FR-1109/S2}
- **GIVEN** a page that logs three console errors while loading
- **WHEN** a journey runs on it
- **THEN** the journey's result does not depend on those errors

#### Scenario: pages open with reduced motion {#verification/FR-1109/S3}
- **GIVEN** a journey with no browser options
- **WHEN** its page evaluates `matchMedia('(prefers-reduced-motion: reduce)').matches`
- **THEN** the result is true
