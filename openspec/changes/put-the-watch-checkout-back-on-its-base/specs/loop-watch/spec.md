## ADDED Requirements

### Requirement: `coding-loop/FR-2258` - the watch checkout is on its base branch before a pin is compared, and a restart that changed no pin does not repeat

Before the watch moves its checkout or compares its pin (`coding-loop/FR-319`, `coding-loop/FR-569`, `coding-loop/FR-1940`), a checkout whose HEAD is not on its local base branch SHALL be checked out on that branch when its tracked files are clean. When they are not clean, or the checkout fails, the tick SHALL hold with the one open inbox item keyed `pin:<branch>` naming the checkout, start nothing, run no `mix deps.get` and not exit. A move onto a commit with another pin SHALL run `mix deps.get` only once the checkout's HEAD is at that commit. A pin restart SHALL record its checkout pin and running pin in the item; a restart whose two pins equal the recorded ones SHALL hold the tick with the item instead of exiting with status 75. A watch on the runtime its host row declares (`runtime:`, built in `~/.local/share/lagrange/<checkout>/src`) SHALL NOT compare that commit with the pin: it keeps starting work, no switch moves it and no `runtime-lag` item asks.

#### Scenario: a detached clean checkout goes back on its base and follows it {#coding-loop/FR-2258/S1}
- **GIVEN** a fixture product checkout whose BEAM runs Lagrange pin A, with HEAD detached at its commit and clean, and a base commit that either changes no lock or pins B
- **WHEN** the watch ticks with a `deps.get` seam that succeeds
- **THEN** HEAD is on `main` at the new commit in both cases; with no lock change the seam never ran and the watch does not exit; with pin B the seam ran at the new commit and the watch exits with `{:shutdown, 75}`

#### Scenario: a detached dirty checkout holds the tick {#coding-loop/FR-2258/S2}
- **GIVEN** the checkout of `coding-loop/FR-2258/S1` with a changed tracked file and a base commit that pins B
- **WHEN** the watch ticks twice
- **THEN** each tick holds with one waiting reason naming the checkout, starts nothing, leaves HEAD where it was, the one `pin:main` item names the checkout, the seam never ran and the watch does not exit

#### Scenario: a restart onto the same pins holds instead of exiting {#coding-loop/FR-2258/S3}
- **GIVEN** a checkout moved outside the watch onto a commit that pins B while the BEAM runs A, and a first tick that exited 75
- **WHEN** the watch, still running A, ticks again
- **THEN** the seam ran, the tick holds with a reason naming the same pins, starts nothing and does not exit, and the first tick at pin B closes the item

#### Scenario: a runtime the host declares is not held for its pin {#coding-loop/FR-2258/S4}
- **GIVEN** a watch whose `LAGRANGE_PATH` is the runtime its host row declares, running pin A, and a base commit that pins B
- **WHEN** the watch ticks twice
- **THEN** the first tick moves the checkout and restarts once, the second one holds nothing and leaves no `pin:main` item, while a watch on any other path holds as in `coding-loop/FR-2258/S3`
