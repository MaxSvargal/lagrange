## MODIFIED Requirements

### Requirement: `verification/FR-060` — a router's live routes are derived

For every live route of a router, the test kit SHALL run three examples:
- signed out: the route redirects to sign-in, unless its `live_session` is
  public;
- signed in with a role the `live_session` admits: the route mounts;
- signed in, with a path parameter naming another tenant's record: the
  route answers not found.

A signed-in example SHALL pass only when the route answers 200 or
redirects to a path the `use` lists as admitted; any other redirect SHALL
fail naming the route and where it went. The `use` SHALL take `only:` and
`except:`, each a list of paths or `live_session` names, and
`__lagrange_underivable__/0` SHALL list each route they leave out with
that reason. A route with a path parameter SHALL get its signed-in and
other-tenant examples when the `use` names, for that parameter, a function
that makes a record in a given tenant; without one the route SHALL be
listed as underivable. The kit SHALL sign each signed-in example in through
the sign-in option the product passes once (`testing/FR-036`), and the
product's case SHALL need no tag handling for it. A `use` that derives no
example SHALL fail to compile, naming the router and the filters.

#### Scenario: a signed-out visit is redirected {#verification/FR-060/S1}
- **WHEN** the derived routes suite visits a non-public live route signed out
- **THEN** it is redirected to sign-in

#### Scenario: another tenant's record is not found {#verification/FR-060/S2}
- **GIVEN** a route with an `:id` parameter
- **WHEN** a signed-in member visits it with another tenant's record id
- **THEN** the route answers not found, and no data of that record is rendered

#### Scenario: a redirect nobody listed fails {#verification/FR-060/S3}
- **GIVEN** a router whose guarded routes redirect every signed-in member to `/account/password`, and a `use` that lists no admitted redirect
- **WHEN** the derived routes suite runs
- **THEN** every signed-in example fails, naming its route and `/account/password`

#### Scenario: routes are filtered {#verification/FR-060/S4}
- **GIVEN** a `use` with `except: [:test_only]` over a router whose `test_only` live session holds two routes
- **WHEN** the suite is compiled
- **THEN** no example is derived for those two routes, and `__lagrange_underivable__/0` lists each with the reason that `except:` left it out

#### Scenario: a path parameter with a record maker {#verification/FR-060/S5}
- **GIVEN** a guarded route `/notes/:id` and a `use` that names a record maker for `:id`
- **WHEN** the derived routes suite runs
- **THEN** the signed-in example visits a record of the signed-in tenant and the route mounts, and the other-tenant example visits a record of another tenant and the route answers not found

#### Scenario: no sign-in glue in the product's case {#verification/FR-060/S6}
- **GIVEN** a product whose conn case handles no `signed_in:` tag, and whose sign-in option names a function that signs a conn in for a role
- **WHEN** the derived routes suite runs
- **THEN** every signed-in example is signed in through that function and mounts

### Requirement: `verification/FR-034` — journeys are one form for pages and products

`use LagrangeWeb.Journey` SHALL declare journeys:
- each journey's state SHALL be built from `given` and `actor`, as in the
  examples kit;
- its steps SHALL be a person's acts (`visit`, `fill`, `press`,
  `answer`), run through `Phoenix.LiveViewTest`;
- each `expect` SHALL be asserted after the step before it.

A failure SHALL name the journey and the step's ordinal. This includes a
`press` of an action the page does not show. Each journey SHALL be keyed
`journey:<module>/<name>`.

A journey marked `smoke: true` SHALL be tagged `:playwright` and run in
a browser. No other journey SHALL be. The number of smoke journeys
SHALL NOT exceed the integer in `apps/axonn_web/smoke.ceiling`.

An `actor` SHALL sign the journey in through the sign-in option the
product passes once (`testing/FR-036`), and every `visit` after it, through
LiveView's test client or in a browser, SHALL carry that signed-in session.
A journey with no `actor` SHALL visit signed out. `press` SHALL take, as
well as a gate action's name, a CSS selector or a button's text on any
page, and SHALL submit the form that holds the control with the values
`fill` gave. `expect shows:` and `hides:` SHALL take text as well as a
selector.

#### Scenario: a journey answers a gate through the page {#verification/FR-034/S1}
- **WHEN** a journey parks an AskPipeline run, visits it, expects the approve action and the copies field, presses approve, and expects the gate decided and gone
- **THEN** the journey passes, keyed under `journey:`, and is not tagged `:playwright`

#### Scenario: a failure names the journey and the step {#verification/FR-034/S2}
- **WHEN** one journey presses an action the page does not show, and another expects a decision that was not made
- **THEN** the first fails naming the journey, `publish_now` and step 3, and the second fails naming the journey and step 4

#### Scenario: smoke journeys stay under the ceiling {#verification/FR-034/S3}
- **WHEN** the smoke journeys are listed, and a journey without `smoke: true` is compiled
- **THEN** there is at least one, there are no more than the ceiling, each is tagged `:playwright`, and the other is not

#### Scenario: an actor's visits are signed in {#verification/FR-034/S4}
- **GIVEN** a product screen that only a signed-in member may open, and a journey without `smoke: true` that says `actor :member` and then visits it twice
- **WHEN** the journey runs
- **THEN** both visits mount the screen for the member, and the same journey without `actor` fails naming its first visit and the redirect to sign-in

#### Scenario: a product's own button is pressed {#verification/FR-034/S5}
- **GIVEN** a product screen listing the member's current session and one other, the other with a button labelled `End session` that is not a gate action
- **WHEN** a journey signed in as the screen's member presses `text: "End session"` and expects `shows: [text: "1 session"]`
- **THEN** the journey passes

#### Scenario: missing text names the step {#verification/FR-034/S6}
- **GIVEN** the same screen
- **WHEN** one journey presses `text: "Sign out everywhere"`, which the screen does not draw, and another expects `shows: [text: "No sessions"]` after its first step
- **THEN** the first fails naming the journey, the text and step 2, and the second fails naming the journey, the text and step 2
