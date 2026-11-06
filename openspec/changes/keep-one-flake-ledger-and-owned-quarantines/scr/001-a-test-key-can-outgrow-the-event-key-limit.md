# SCR-001: a test key can outgrow the 80 bytes an event key may hold, and its flake is then dropped

Recommended: accept the replacement below; it states the hashed form the code already writes and closes the two cases it still drops.

Status: accepted
Decision: accepted as proposed (owner, 2026-11-06)

## Trigger

Signature: contradiction
Criterion: `testing/FR-1083` (this change) against `verification/FR-1128` and design D4 of `record-agent-work-in-one-event-shape`
Iterations affected: 0 (raised by the lane review of `lane/metrics` at 873435e37)
Cost to date on this criterion: $0.00

## Current text

> A flake SHALL be a `flake` event (`verification/FR-1127`) keyed by the
> test, with its source: [...]

Design D1:

> A test is keyed by `<app>/<path relative to the app>:<test name hash>`,
> the hash being the first 12 hex of SHA-256 over the full ExUnit test
> name.

Design D4 of `record-agent-work-in-one-event-shape`:

> `Gatehouse.Events.append/4` rejects any string value in `data` over 80
> bytes or holding a space, and the writers pass keys.

## Why the loop cannot satisfy it

The two approved texts cannot both hold for every test. MEASURED
2026-11-06 on `lane/metrics` at 873435e37: of 1,179 tracked
`*_test.exs` files, 439 give a D1 key over 80 bytes; the longest is 158
(`lagrange_admin_kit/test/promoted/admin_screens_state_the_override_and_survive_bad_input/...`).
The promoted-scenario directories make long paths the norm, not the
exception.

Task 1.1 met this and chose, in "Implementation decisions", to put `~`
and a 12-hex hash of the path in place of the path when the key is over
80 bytes. That form is not in D1 or in the requirement, and it still
fails in two cases, where `Events.append/4` refuses the row, the writer
prints the error and no flake is recorded, so `testing/FR-1083`'s "every
observed flake is one event" does not hold:

- an app directory whose name holds whitespace: the hashed form keeps
  the app name, so the key still holds a space;
- an app directory name over 53 bytes (80 less `/~`, 12 hex, `:` and
  12 hex), which includes a suite with no `mix.exs`, keyed under the
  checkout root's name.

A reader also had to learn the hashed form without a requirement saying
it exists: `mix gatehouse.flake.rate` printed no name for any of the 439
hashed keys until this lane fixed the lookup (task 3.1's second
`Fault-injection:` record), so the requirement's promise that the
command prints each flaky test held only for short paths.

## Fault layer

Spec

`testing/FR-1083` says a flake is keyed by the test without saying what
the key is, and its design picks a form that `verification/FR-1128`
refuses for over a third of this repository's tests. The fix is the
key's definition, not the code.

## Proposed replacement

Append to the body of `testing/FR-1083`:

> A test key SHALL be `<app>/<path>:<name hash>`, at most 80 bytes with
> no whitespace. When that form is longer or holds whitespace, the path
> SHALL be replaced by `~` and the first 12 hex of SHA-256 over it; when
> the app name still makes the key too long or holds whitespace, the app
> name SHALL be replaced the same way. Every reader that prints a test
> SHALL resolve either form to the test's file and name.

Add a scenario:

> #### Scenario: a long key keeps its event {#testing/FR-1083/S4}
> - **GIVEN** a fixture test whose plain key is over 80 bytes, in an app directory whose name holds a space
> - **WHEN** it passes and is recorded, then fails with no file changed
> - **THEN** one `recorder` flake is written with a key of at most 80 bytes and no whitespace, and `mix gatehouse.flake.rate` prints its name

Replace D1's first sentence with the requirement's text above, and move
the "A test key over 80 bytes" implementation decision into D1.

Add to `contract.yaml`:

```yaml
  - id: testing/FR-1083/S4
    test: test/gatehouse/tests/flake_events_test.exs
    app: gatehouse
```

Add a task after 1.3:

> 1.4 Write `testing/FR-1083/S4` first in
> `packages/gatehouse/test/gatehouse/tests/flake_events_test.exs`; red on
> the base, where the key keeps the app name with its space and no event
> is written. Then hash the app name in `Gatehouse.Tests.Flake.key/3`
> when the key still does not fit, and resolve `~` app names in
> `Gatehouse.Tests.FlakeRate`. Oracle: a key that cuts to 80 bytes
> instead of hashing fits, but merges two tests sharing an 80-byte
> prefix and prints the wrong name; a fixture with two such tests fails
> it.

## Behavior change?

**YES**, narrowly.

For a test in an app whose directory name holds whitespace or is over
53 bytes, a flake is recorded where today it is dropped with a printed
error. For every other test the key is the one the code writes now: the
439 long-path keys already take the `~` form, and the 740 others are
unchanged. A person decides because the event file gains rows it does
not hold today, and because the hashed app form is new.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (the S4 row, in `proposed/contract.yaml` until reapproval)
- [x] specs/testing/spec.md (`testing/FR-1083` body and S4)
- [x] design.md (D1)
- [x] tasks.md (task 1.4; regenerate, do not hand-patch)
- [x] tests for `testing/FR-1083/S4`

## Alternatives considered

- Let the `test` value of a `flake` event exceed 80 bytes. Rejected: it
  weakens `verification/FR-1128`, another change's approved hygiene
  rule, for one writer; the 80-byte bound is what keeps free text out of
  events, and a per-field exception is a second rule to keep honest.
- Always hash the path. Rejected: 740 of 1,179 keys are readable today,
  and a person reading an event or a register row learns the file from
  them without a lookup.
- Cut the key to 80 bytes. Rejected: tests under one promoted directory
  share long prefixes, so cutting merges distinct tests into one key and
  sums their flakes.
- Leave the requirement as it is and accept the dropped rows. Rejected:
  the requirement's first sentence is that every observed flake is one
  event, and a dropped row is exactly the silent miss the ledger exists
  to end.

## Decision

Decided 2026-11-06: accepted as proposed (owner, 2026-11-06, in the
orchestrator's chat). Behavior changes as the SCR says: a test in an
app whose directory name holds whitespace, or makes the hashed-path
key too long, is now recorded under `~<hash>/~<hash>:<hash>` where it
was dropped. Applied: the key's definition appended to
`testing/FR-1083` and scenario S4 added in `specs/testing/spec.md`;
D1 states the key and its two hashed forms, and the "A test key over
80 bytes" implementation decision moved into it; task 1.4 added and
done test-first, `Gatehouse.Tests.Flake.key/3` hashing the app name and
`Gatehouse.Tests.FlakeRate` resolving it through `Flake.app?/2`. The S4
contract row is in `proposed/contract.yaml` beside SCR-002's S5 row,
and becomes the contract when the change is reapproved; the approved
`contract.yaml` is unchanged.
