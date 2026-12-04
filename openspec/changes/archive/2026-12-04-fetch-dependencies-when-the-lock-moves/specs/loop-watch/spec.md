## ADDED Requirements

### Requirement: `coding-loop/FR-569` - a moved mix.lock fetches the dependencies and restarts the watch

When the watch moves its checkout onto a new base commit
(`coding-loop/FR-268`) whose Lagrange pin equals the running one but
whose `mix.lock` differs from the `mix.lock` of the commit the checkout
is on, it SHALL move the checkout, run `mix deps.get`, and exit with
status 75 so its service starts it on the new dependencies, the restart
path of `coding-loop/FR-319`, without opening an inbox item. A
`deps.get` that fails SHALL leave the checkout on the old commit, start
nothing, keep one open item keyed `pin:<branch>` naming the commit and
the command's last lines, and retry on the next tick, with no exit. A
commit whose `mix.lock` equals the checkout's SHALL move the checkout
with no `deps.get` and no exit.

#### Scenario: a moved lock with no pin fetches and restarts {#coding-loop/FR-569/S1}
- **GIVEN** a fixture checkout whose `mix.lock` pins no Lagrange, and a base commit that changes one hex package's version in it
- **WHEN** the watch ticks with a `deps.get` seam that succeeds
- **THEN** the `:start` seam is never called, the checkout is at the new commit when the seam runs, no `pin:main` item is open, and the watch exits with `{:shutdown, 75}`

#### Scenario: a failed fetch of a moved lock holds the old commit {#coding-loop/FR-569/S2}
- **GIVEN** a fixture checkout at pin A, and a base commit at pin A that changes one hex package's version in `mix.lock`
- **WHEN** the watch ticks twice with a `deps.get` seam that fails with "could not fetch"
- **THEN** each tick starts nothing and leaves the checkout on the old commit, one `pin:main` item names the new commit and "could not fetch", the seam ran once per tick, and the watch does not exit

#### Scenario: an unchanged lock moves the checkout without a fetch {#coding-loop/FR-569/S3}
- **GIVEN** a fixture checkout at pin A, and a base commit that leaves `mix.lock` as it is
- **WHEN** the watch ticks
- **THEN** the checkout is at the new commit, the `deps.get` seam never ran, and no `pin:main` item is open
