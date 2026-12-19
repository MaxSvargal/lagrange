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

### Requirement: `coding-loop/FR-10315` - a runtime copy the upgrade can use, and a bump tried again

A runtime copy SHALL be a git checkout whose `origin` is the lock's URL and
whose local branches follow `origin`'s, so `mix lagrange.upgrade` under it
fetches a later ref and finds it on a branch. `mix lagrange.upgrade` run by
the pin bump SHALL build in the worktree's own build root, never the
watch's (`MIX_BUILD_ROOT`, `MIX_BUILD_PATH` unset). A failed pin bump of a
tag SHALL be tried again once an hour has passed since its last try, three
tries in all, replacing the single try of `coding-loop/FR-653`.

#### Scenario: a later tag is fetched into the copy {#coding-loop/FR-10315/S1}
- **GIVEN** a watch switched to a runtime copy of commit B
- **WHEN** the lock's repository tags a later commit on `main` and the copy fetches its `origin`
- **THEN** the copy holds the tag and a local branch contains it

#### Scenario: a failed tag is tried again {#coding-loop/FR-10315/S2}
- **GIVEN** a stable tag whose upgrade fails
- **WHEN** the watch ticks at once, after an hour, after two and after three
- **THEN** it skips the tag, tries it, tries it, and skips it for good, with one `pin-bump:` item

### Requirement: `coding-loop/FR-10316` - the running commit is the compiled one, and the first copy is made

The commit a watch runs SHALL be the `HEAD` of the framework checkout its
code was compiled from, recorded in the compiled code, never read from
`mix.lock` or a directory name; only code compiled outside git reads the
lock. A lock that pins no git `lagrange` SHALL be in step with any running
commit. A watch whose unit has the drop-in `60-<checkout>-runtime.conf` and
runs no runtime copy SHALL make the first one in `~/.local/share/lagrange`
at its next pin move, as it moves a running copy (`coding-loop/FR-10244`).

#### Scenario: the compiled commit, not the lock {#coding-loop/FR-10316/S1}
- **GIVEN** a watch with `LAGRANGE_PATH` of another shape whose lock pins B
- **WHEN** it reads the commit it runs
- **THEN** it is the commit its code was compiled from

#### Scenario: a declared unit gets its first copy {#coding-loop/FR-10316/S2}
- **GIVEN** a watch without `LAGRANGE_PATH`, first without and then with a `60-<checkout>-runtime.conf` drop-in
- **WHEN** its lock pins B
- **THEN** it runs no copy, then runs one, and its switch makes `~/.local/share/lagrange/<checkout>-<B>`

### Requirement: `coding-loop/FR-10317` - the drop-in of the unit the watch runs in, read back and owned by converge

The runtime switch and the code follow SHALL act on the unit the watch
runs in (`/proc/self/cgroup`), else on the checkout's unit. After the
reload the switch SHALL read the unit's effective `Environment` with
`systemctl --user show`; when it does not name the new copy and build root
it SHALL put the drop-in back, reload, and fail naming the value read. The
`loop_host` converge SHALL remove a `60-*` drop-in of a loop unit other than
`60-<checkout>-runtime.conf` and name every drop-in it does not declare,
without failing.

#### Scenario: the own unit's drop-in {#coding-loop/FR-10317/S1}
- **GIVEN** a watch in the unit `lagrange-seat-7`
- **WHEN** it switches its runtime
- **THEN** the drop-in is `lagrange-seat-7.service.d/60-<checkout>-runtime.conf`

#### Scenario: an overriding drop-in fails the switch {#coding-loop/FR-10317/S2}
- **GIVEN** a hand drop-in `99-hand.conf` setting `LAGRANGE_PATH=/elsewhere`
- **WHEN** the watch switches its runtime
- **THEN** the switch fails naming `LAGRANGE_PATH=/elsewhere` and the runtime drop-in is as it was

#### Scenario: converge owns the drop-ins {#coding-loop/FR-10317/S3}
- **GIVEN** a loop unit with the declared drop-ins, a stale `60-old-runtime.conf` and a hand `99-hand.conf`
- **WHEN** converge runs
- **THEN** the stale one is removed, the declared ones stay, and `99-hand.conf` is named

### Requirement: `coding-loop/FR-10318` - a failed restart is tried again

When the code follow moved the checkout to a head and the restart of the
watch's unit failed, each later tick SHALL restart it again while the
checkout stays at that head, keeping the `code-follow:` item until one
succeeds. The newest event of a kind SHALL be read sorted by time and
sequence with a limit of one.

#### Scenario: the next tick restarts {#coding-loop/FR-10318/S1}
- **GIVEN** a followed landing whose restart fails
- **WHEN** the watch ticks again and the restart succeeds
- **THEN** the unit is restarted, the item closes and the events read `restart_failed` then `restarted`

### Requirement: `coding-loop/FR-10319` - bounded git calls and runtime copies, and a migrated switch

A git call of the loop SHALL be killed after its bound, 120 seconds for a
network verb and 600 for any other unless the caller names one, and SHALL
fail with status 124 naming the bound. A runtime switch SHALL remove every
copy, build root and partial copy of the checkout but the running one, and
the new one when it succeeds, whether it succeeds or not. It SHALL apply
the new code's loop migrations (`mix lagrange.loop migrate`) before it
points the unit at that code.

#### Scenario: a hanging fetch {#coding-loop/FR-10319/S1}
- **GIVEN** a git that never returns
- **WHEN** the loop fetches with a bound of 1 second
- **THEN** the call fails with 124 within seconds, naming the bound

#### Scenario: a failed switch leaves no copy {#coding-loop/FR-10319/S2}
- **GIVEN** a watch on a runtime copy with an older copy beside it
- **WHEN** the compile of the new copy fails
- **THEN** only the running copy remains

#### Scenario: the switch migrates first {#coding-loop/FR-10319/S3}
- **GIVEN** a watch on a runtime copy
- **WHEN** it switches
- **THEN** `mix lagrange.loop migrate` ran with the new copy before the drop-in was written
