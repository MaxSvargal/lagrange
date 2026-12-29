## Context

Under cgroup v2 a process's nice value orders it only against processes of its own cgroup; between cgroups the CPU
goes by the weights of each level. On 178 the levels are the system's `user-<uid>.slice` of each account, then, in the
owner's user manager, `app.slice`, `lagrange.slice` (whose `lagrange-runs.slice` holds the seats and the loop's run
units), `heavy.slice`, `prepush.slice`, `lagrange-filler.slice` and the containers' `user.slice`. A `CPUWeight=idle`
scope, where `lagrange-mix` runs a fallback, gets the CPU only when no sibling wants it.

## Decisions

### D1. The watch's builds never go through `lagrange-mix`

The boot build and the code follow take `ServiceUnit.mix/1`, as `Pin.deps_get/2` already does
(`coding-loop/FR-2236`). A loop host's `lagrange-mix` stays first on the unit's `PATH` for what the loop's runs start
(`coding-loop/FR-2228`); only the watch's own compile of its checkout runs here, in its own cgroup.

### D2. Weights, not nice, and one source

The role writes every weight: `loop.slice` 5000 (above the containers' 2000, so a loop's build is first even while a
heavy run's database is busy), the seats and runs 100, the filler 10, and the owner's system slice 1000 against a pool
lane account's default 100. Weights act only under contention; an idle host still gives a pool lane every core.

### D3. A restart moves the unit

`Slice=` takes effect when the unit starts. The role restarts a running loop unit once when its drop-in changed, as for
a moved env file (`deployment/FR-284`); the run units are their own transient units and keep running.

## Risks

- A pool lane's work on 178 is slower while the loops and seats are busy. That is the owner's order.
- Until the next converge a loop unit stays in `app.slice`.

## Forward review

### Related changes

- `weigh-login-sessions-below-the-gate-units` (`deployment/FR-1941`, approved, not built): caps person accounts'
  sessions with a weight of 25 and a CPU quota. This change weighs the owner's slice up; the two compose.
- `run-checks-below-coders-on-the-loop-host` (`loop-host/FR-1551`, draft): splits checks from coder turns inside the
  user manager; `loop.slice` stays above both.
- `admit-a-fallback-run-under-a-cpu-ceiling` (`deployment/FR-1676`): the fallback slot this change takes the watch out of.

### Options

Two-way door: the weights are role defaults and the drop-ins are removed with the role's files.

### Load and time budget

Two more templated files and one drop-in per loop unit per converge; one system `daemon-reload` when the weight changes.

### Complexity

Five role tasks and two templates; two private functions in `lagrange_loop` change.

### Resource bounds

`loop.slice` takes the memory ceilings of `app.slice`.

### Recursion and re-entry

None. A second converge changes nothing.

### Failure and degraded mode

With no toolchain `mix` the watch holds its tick with a `build` alert naming the directory, as a build that did not
finish; a failed restart is named, not raised.

### Security and tenancy

The system drop-in names only the owner's uid; no other account's slice is written.

### Public interface

Role variables `lagrange_loop_watch_cpu_weight`, `lagrange_loop_owner_cpu_weight` and `lagrange_loop_slice_units`; the
option `:elixir_lib` of `ProductBuild.ensure/2` and `CodeFollow.tick/4`.

### Observability

`systemctl show -p CPUWeight user-<uid>.slice`, `systemctl --user show -p CPUWeight loop.slice` and `-p Slice` of a loop
unit.

### Second and third step

Move the loop's own run units out of `lagrange-runs.slice` into a slice under `loop.slice`, so a loop's turns also
outrank the seats.
