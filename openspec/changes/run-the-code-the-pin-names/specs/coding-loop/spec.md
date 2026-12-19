## ADDED Requirements

### Requirement: `coding-loop/FR-10244` - the watch moves its runtime copy with the pin

When a watch runs a runtime copy of Lagrange (`LAGRANGE_PATH` naming
`<checkout>-<commit>`) and its checkout's `mix.lock` pins another `lagrange`
commit, the watch SHALL check out the pinned commit into
`<checkout>-<commit>` beside the running copy. It SHALL seed
`<checkout>-<commit>.build` from the running build root by reflink copy and
run `mix deps.get` and `mix compile` with both. It SHALL then rewrite the
`LAGRANGE_PATH` and `MIX_BUILD_ROOT` lines of the unit's drop-in
`60-<checkout>-runtime.conf`, keep its other lines, reload the user manager
and restart. It SHALL remove the copies and build roots other than the new
and the running ones. A failed step SHALL leave the drop-in as it was and
hold the tick with the `pin:` item. The commit such a watch runs SHALL be
its copy's, never the lock's.

#### Scenario: a moved pin gets its runtime copy {#coding-loop/FR-10244/S1}
- **GIVEN** a watch on the runtime copy `product-aaaaaaaaaa`, an older copy beside it and a drop-in with one other line
- **WHEN** the lock pins commit B
- **THEN** `product-<B>` holds B, its build root holds the running one's files, `deps.get` and `compile` ran with both, the drop-in names both and keeps its other line, the user manager was reloaded, and only the running and the new copy remain

#### Scenario: a failed compile leaves the unit {#coding-loop/FR-10244/S2}
- **GIVEN** the same watch
- **WHEN** `mix compile` of the new copy fails
- **THEN** the switch fails naming the compile, the drop-in is unchanged and the user manager is not reloaded

#### Scenario: the running commit is the copy's {#coding-loop/FR-10244/S3}
- **GIVEN** a watch whose `LAGRANGE_PATH` is a runtime copy at A and whose lock pins B
- **WHEN** the watch reads the commit it runs
- **THEN** it is A; a `LAGRANGE_PATH` of another name is no runtime copy

### Requirement: `coding-loop/FR-10245` - the running platform commit beside the pin

Each watch tick SHALL record one `runtime` event when the commit it runs, the
`lagrange` pin of its base or its settings changed since the last one.
`mix lagrange.loop status` (text and `--json`) and the orchestrator brief
SHALL show that commit beside the pin, and since when they are apart. While
they are apart for over 30 minutes one `runtime-lag` item SHALL ask the
orchestrator; it SHALL close once they meet.

#### Scenario: a long gap asks the orchestrator {#coding-loop/FR-10245/S1}
- **GIVEN** a watch running A whose base pins B
- **WHEN** it ticks, again 31 minutes later, then once it runs B
- **THEN** status and the brief show A beside B, the second tick opens one `runtime-lag` item for the orchestrator, and the third closes it

### Requirement: `coding-loop/FR-10246` - a changed runtime ends a refusal's backoff

A refusal recorded before the newest `runtime` event, a change of the
running code, the pin or the settings, SHALL hold no change and SHALL not
count toward the identical refusals in a row (`coding-loop/FR-312`).

#### Scenario: changed settings restart a held change {#coding-loop/FR-10246/S1}
- **GIVEN** a change refused twice with the same reason and held by its backoff
- **WHEN** the loop's settings change on the base
- **THEN** the next tick starts it
