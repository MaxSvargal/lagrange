## ADDED Requirements

### Requirement: `coding-loop/FR-1940` - the watch restarts whenever its checkout pins other Lagrange code than it runs

On every tick, after its own move of the base (`coding-loop/FR-319`) or none, the watch SHALL compare the Lagrange pin in its checkout's `mix.lock` with the pin of the code its BEAM runs, whoever moved the checkout. When they differ it SHALL keep the one open inbox item keyed `pin:<branch>` naming both pins, run `mix deps.get`, and exit with status 75, starting no loop, no plan run and no staging deploy. A `deps.get` that fails SHALL hold the tick with the item and the command's last lines, leave the checkout where it is, and retry on the next tick, with no exit. The pin of the running code SHALL be the one the watch read on its first tick.

#### Scenario: a checkout moved by another path onto a new pin restarts the watch {#coding-loop/FR-1940/S1}
- **GIVEN** a fixture product checkout whose BEAM runs Lagrange pin A, moved by a `git pull` outside the watch onto a commit that pins B
- **WHEN** the watch ticks with a `deps.get` seam that succeeds
- **THEN** the seam ran at the moved commit, the `:start` seam is never called, one open item keyed `pin:main` names A and B, and the watch exits with `{:shutdown, 75}`

#### Scenario: a failed fetch of a moved checkout holds every tick {#coding-loop/FR-1940/S2}
- **GIVEN** the checkout of `coding-loop/FR-1940/S1` and a `deps.get` seam that fails with "could not fetch"
- **WHEN** the watch ticks twice
- **THEN** each tick starts nothing, the checkout stays at the moved commit, the watch does not exit, the same single item holds "could not fetch", and the seam ran once per tick

#### Scenario: the running pin is the one the first tick read {#coding-loop/FR-1940/S3}
- **GIVEN** a watch with no `:pin` option whose first tick ran on a checkout pinning A
- **WHEN** the checkout is pulled onto a commit pinning B and the watch ticks again
- **THEN** the `deps.get` seam runs at the moved commit, the item names A and B, and the watch exits with `{:shutdown, 75}`
