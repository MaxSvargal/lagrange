## ADDED Requirements

### Requirement: `coding-loop/FR-741` - the checkout's deps follow its lock at every tick

At each tick, before it starts a loop or a delivery, the watch SHALL
compare the sha256 of the checkout's `mix.lock` with the stamp
`deps/.lagrange-lock`, which the watch, `Lagrange.Loop.Pin` and `mix
lagrange.loop setup` write after each fetch that succeeds. On a
difference or no stamp, whatever moved the checkout, it SHALL run `mix
deps.get` once under the checkout's build lock and write the stamp.
When the fetched lock pins other Lagrange code than the watch runs, the
watch SHALL then exit 75 so its service starts it on the new pin, as
`coding-loop/FR-319` does. A fetch that fails SHALL keep one
`deps:<checkout>` item with the end of its output, `status` SHALL name
it, and the commands the watch starts SHALL run with `--no-deps-check`
until a fetch succeeds, when the item closes.

#### Scenario: a landing moved the lock {#coding-loop/FR-741/S1}
- **GIVEN** a checkout whose `mix.lock` was moved by a landing's follow, not by the watch's advance, and a stamp of the old lock
- **WHEN** the watch ticks
- **THEN** it runs the deps fetch once before any start, writes the stamp of the new lock, and the next tick fetches nothing

#### Scenario: a failed fetch is named and commands run on {#coding-loop/FR-741/S2}
- **GIVEN** a checkout whose lock differs from its stamp and a fetch that fails with `could not resolve host`
- **WHEN** the watch ticks and starts a delivery
- **THEN** one `deps:` item holds the fetch's last lines, `status` names it, the delivery's command carries `--no-deps-check`, and a later tick whose fetch succeeds closes the item

#### Scenario: a new Lagrange pin restarts the watch {#coding-loop/FR-741/S3}
- **GIVEN** a lock moved by a landing to a Lagrange pin other than the running one
- **WHEN** the watch ticks and the fetch succeeds
- **THEN** the watch exits 75 before it starts anything

### Requirement: `coding-loop/FR-742` - the watch builds the checkout once before its deliveries

When a tick finds the checkout's commit or its deps stamp changed since
the watch's last compile, the watch SHALL compile the checkout once
under its build lock before it starts deliveries, and record the commit
it built. A delivery the watch starts on a current build SHALL neither
compile the project nor take the checkout's build lock, so the
deliveries of one tick run side by side. A compile that fails SHALL be
named in `status` and the deliveries SHALL start as now, each compiling
for itself.

#### Scenario: two deliveries after a move run side by side {#coding-loop/FR-742/S1}
- **GIVEN** a checkout moved one commit and two decided asks
- **WHEN** the watch ticks
- **THEN** it compiles once, then starts both deliveries, and neither delivery's command takes the build lock or prints a wait on it

#### Scenario: an unmoved checkout is not compiled again {#coding-loop/FR-742/S2}
- **GIVEN** a checkout the watch built at its current commit
- **WHEN** the watch ticks with a decided ask
- **THEN** no compile runs and the delivery starts
