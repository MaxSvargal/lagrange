## Context

`LagrangeHost.Source` reads the converge's commit and the `lagrange` pin of `mix.lock`
(`packages/lagrange_host/lib/lagrange_host/source.ex:30`); the lock entry also holds the pin's `git:` URL, the remote
whose `main` this change compares with. `mix host.converge --lagrange REF` already clones the Lagrange checkout under
`_build/lagrange/` (`packages/lagrange_host/lib/mix/tasks/host.converge.ex:62`), outside `deps/`.

## Evidence

- 2026-11-27 (orchestrator, 17:30Z): `check-host-178` pinned Lagrange `27b006fa4` for days; its deployed
  `lagrange-lane-gate` lacked `deployment/FR-533`, `deployment/FR-560`, `deployment/FR-567` and the warm Hex cache, all
  on `main`. The pin was moved by hand to `9202109c3` the same day, after seats, floors and ceilings had been tuned by
  hand on exit 75 refusals and cold seats.
- `Source.item/1` (`packages/lagrange_host/lib/lagrange_host/source.ex:53`) returns `ok` when the commit is the pin,
  whatever the pin's age; the canary script (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-canary:64`)
  reads only the landed sha.

## Decisions

### D1. The lag read

The remote is the `git:` URL of the `lagrange` entry of `mix.lock`; `main` is `git ls-remote URL refs/heads/main`. The
counts come from a bare scratch repository `_build/lagrange/main.git` of the host repository, fetched from that URL
(`+refs/heads/main:refs/heads/main`), never `deps/lagrange`: `git rev-list --count PIN..MAIN` and the same with the path
`packages/lagrange_host/priv/ansible`, which holds every role and, under `roles/loop_host/files`, every gate script.
Git runs with `GIT_TERMINAL_PROMPT=0`. A failed read gives a `warn` row naming the step and the error, never a failure.
The row is `warn PIN-LAG pin P, main M of URL: N commits behind, K touch packages/lagrange_host/priv/ansible (roles and
gate scripts)`, or `ok PIN-LAG pin P is main of URL`. A repository without a git pin prints no lag row (the pin row
already warns).

### D2. `--follow-main`

Before the converge, the task reads `main` as in D1 (a failed read refuses here: the caller asked for the move), replaces
the pin sha in the root `mix.exs` where it is written, and runs `mix deps.update lagrange` in the repository. A failed
update restores `mix.exs` and `mix.lock` and raises. It prints `follow-main: pin P moved to main M of URL by mix
deps.update lagrange; commit mix.exs and mix.lock in this repository`, then runs `mix host.converge` again without the
flag, so the moved `lagrange_host` code converges. `--follow-main` with `--lagrange REF` or with `LAGRANGE_PATH` set is
refused: both converge from another source than the pin.

### D3. The stamp

`lagrange_loop_gate_stamp` defaults to `lagrange-gate.stamp` in the directory of `lagrange_loop_lane_gate`. The task
right after the lane-gate copy writes `commit SHA` there when the converge passed `lagrange_source`, with no `always`
tag: it moves only with the scripts. `lagrange-lane-gate` reads `$LAGRANGE_GATE_STAMP`, default the stamp beside
itself, and appends `scripts of lagrange SHA (STAMP)`, or `no stamp at STAMP`, to its usage line; `heavy seat` prints
`lane-gate: scripts of lagrange SHA (STAMP)` before the text report, and on stderr before a `--json` one, so the JSON
stays one document.

### D4. DRIFT

Each `lagrange-canary` run whose landed tree holds `packages/lagrange_host/priv/ansible` reads the stamps: its own host's
(`$LAGRANGE_GATE_STAMP`, default beside the script) and each host of `$LAGRANGE_CANARY_CHECK_HOSTS`, read as the stamp
in the usage line of `ssh -i $LAGRANGE_CANARY_CHECK_KEY HOST lagrange-lane-gate`, which prints usage and starts
nothing. The unit sets both from `lagrange_loop_check_hosts` and `lagrange_loop_check_host_key`. A host is in drift when
the mirror holds commits in `STAMP..LANDED` that touch `packages/lagrange_host/priv/ansible` and the oldest of them was
committed over `$LAGRANGE_CANARY_DRIFT_S` (7200) seconds ago, or when it has no stamp. The run prints `canary: DRIFT HOST
stamp S main M: N behind, K touch the roles or gate scripts, the oldest A s ago` into its log and its output and adds
`note=drift:HOST,...` to its `canary` row. Drift never changes the row's status, so it never holds the stable tag of
`deployment/FR-487`. An unreachable host, or a stamp the mirror does not hold, is printed as `canary: drift of HOST
unknown: ...` and not counted.

## Risks

- The scratch fetch costs one full fetch of Lagrange on a host repository's first lag read (then incremental). It runs
  under `_build/`, which a host repository already holds for `--lagrange`.
- The 2 h grace counts from the committer time, which a rebase resets; a landing train commits on landing, so the time
  is the landing's.
