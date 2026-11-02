## Context

A heavy run is a process tree: `mix prepush` starts `mix test` lanes, a lane's test starts
Molecule, Molecule starts Docker. What the machine has to serialize is the top of that tree, and
within it what the Docker VM's disk cannot hold twice (`testing/FR-935`'s 1235 MB side by side).
Lanes side by side are the gate's design and stay.

The failure to fix is not in `DockerDisk`'s port: a dead BEAM frees it. The failure is that the
lock could only wrap a function, so a person running a scenario by hand reserved it with a
separate sleeping process whose life had nothing to do with the work. That process was alive, so
no liveness check would have freed it. The fix is that nothing holds the lock except the work.

## Decisions

### One lock, on the port the Docker lock already uses

The two locks would guard the same thing, and a Molecule run inside a prepush has to know about
both anyway. Port 47047 stays, so a line or product still on `DockerDisk`, and any `lock.py` left
running, excludes correctly during the change.

Alternatives considered for the primitive:

| Primitive | Dead holder | Why not |
|---|---|---|
| Listening loopback port | the kernel frees it at once, `kill -9` included | chosen |
| `flock(2)` | the kernel frees it, but a child inherits the descriptor and keeps it | no `flock` in the BEAM or on macOS |
| Pid file with `O_EXCL` | needs a stale check, racy, and pids are reused | leaves state to reconcile |

The BEAM spawns children through `erl_child_setup`, which closes inherited descriptors, so a
child that survives its holder does not keep the port. `testing/FR-935/S3` proves this with a
live child.

### Two calls, because the tree has two levels

`hold/2` is a whole run: it takes the port and sets `GATEHOUSE_HEAVY_RUN` for its OS children.
`turn/2` is one scenario or image build: inside a run it takes the run's second port, 47048;
alone it takes the machine's port like any run.

A single reentrant call does not work. If a child inside a run passed straight through, two
Molecule lanes of one prepush would fill the VM again, which is what `testing/FR-935` exists to
stop. If every call took both ports, a prepush would hold the second port and block its own
Molecule test. Only descendants of the one holder of 47047 reach 47048, so no wait cycle exists.

`turn/2` sets no environment, so two async tests in one BEAM both go for the same port. That is
why it can be used under `async: true`, as the Molecule tests are.

### Being inside is checked, not assumed

`GATEHOUSE_HEAVY_RUN` carries a token the holder also writes to its record. A process is inside
when its token matches the record and the port is held. A lane that outlived a killed holder
fails the check and queues like anyone else, rather than running beside the next run on a
leftover variable.

### The record says who, and decides nothing

`$XDG_STATE_HOME/gatehouse/heavy-PORT`, `~/.local/state` by default, holds the label, pid, directory and start time, written
after the bind and removed before the close, so a release cannot delete the next holder's record.
It lives under the home directory because each lane has its own `TMPDIR`. A waiter prints it,
checking the pid first; a record with no live process prints as an unknown holder with the `lsof`
line. The lock's truth is only ever the port.

### `mix gatehouse.heavy -- COMMAND` removes the reason for a sleeper

A hand-run `molecule test -s push_deploy` or `docker build` needed a way to hold the lock, and had
none. The task runs the command under `hold/2` and exits with its status.

### `Molecule.run/4` takes the turn, unless a stub runs it

This reverses a decision in `run-disk-heavy-container-tests-in-turn`, which left the lock to the
callers so stubbed tests would not wait behind a real run. Taking it only when no `:runner` is
passed keeps that property, closes the `mix host.rehearse` gap, and means a new Molecule test
cannot forget it.

### `lagrange_host` reaches Gatehouse softly

`Molecule.run/4` is library code and `gatehouse` is a dev and test dependency of every project
that has it. A real dependency would diverge from each product's `only: [:dev, :test]`, and
Gatehouse depending on the host package is the wrong way round. A new package for one module costs
more than a `reaches` row in `ops/layers.exs` and a `Code.ensure_loaded?/1`, the form
`LagrangeTestKit.Tiers` already uses. Where Gatehouse is absent no gate is running either, so
there is nothing to take turns with.

### The Docker tier uses the tier mechanism that exists

`Ops.TierLanes` already gives a tier a gate lane, makes `mix test.affected` hold it back and records
it in its own store. `:integration_docker` gets `lane: {:gate, [...]}` for `lagrange_host`, `ops`
and `lagrange_browser`. The narrower option, excluding it in `lagrange_host`'s helper alone, would
leave `Axonn.Platform.BackupsContainerTest` building an image from `mix test.affected`. The
prepush steps keep the tier: `affected` runs `test.affected --gate`, which adds `due_tiers/0`.
`package_repeat`'s three seeds no longer repeat the containers, a saving on a push that changes
`lagrange_host`. A machine with no Docker prints that the tier did not run, from the tier's probe,
instead of failing every scenario.

### Test timeouts count the wait

ExUnit's timeout covers the lock wait in a test body, and `mix prepush` took 1678 s, MEASURED
2026-09-26. The Molecule tests go to 90 minutes, the CI job's own ceiling, so a test run beside a
push waits instead of timing out and costing a rerun.

### `mix test.lanes` holds for the whole tree, with or without `--full`

Both start every suite, and only recording differs. A run with arguments of its own, such as
`--only`, or `--set`, or `--dry-run`, does not hold: its load is the caller's choice and a
Docker test in it takes its own turn.

### `mix gatehouse.fix` runs every fix, then raises

A failed fix does not stop the next one, because the fixes are independent. `apply_fixes/2`
returns the commands that failed and `fix/2` raises naming them.
