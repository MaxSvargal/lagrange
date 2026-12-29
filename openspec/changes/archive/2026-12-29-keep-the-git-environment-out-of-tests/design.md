## Context

A path-less `git init --bare` under an inherited `GIT_DIR` flipped the loop
checkout on 178 to bare. Three layers each stop one part of it: the test VM
(no inherited location), the test source (no path-less bare init), and the
host (a flipped checkout is repaired and named).

## Decisions

### D1. One helper for the test VM's git environment

`Gatehouse.Tests.GitEnv.isolate/0` deletes the seven location variables and
the `GIT_CONFIG_*` injection variables, then sets the hermetic config of
`testing/FR-1443`. `Gatehouse.Tests.Recorder.attach/0`, the one call every
package test helper makes, calls it, so no suite can forget it. The test kit
keeps its own list (`testing/FR-1620`) because Gatehouse is an optional
dependency of the kit; `GitEnv.location/0` is the list the scenario checks.

Alternative: clear the variables in each `test_helper.exs`. Rejected: many
copies, and a new package would miss it.

### D2. A hygiene row for a path-less bare init

The row matches an argument list, a `~w` list or shell text holding `init`
and `--bare` followed only by flags (and `-b NAME`). It names
`git init --bare -b main PATH`. It is a source rule, not a test, so it runs on
every diff (`testing/FR-1442` is the sibling row for the branch).

### D3. Repair on the host, then alert

The converge runs, as the account, a short script that sets `core.bare` back
to `false` when it is `true` and reports the change; a debug task names it.
The health collector, which already runs as root every few minutes, does the
same for each `~/loops/*` checkout of each loop account through `runuser`, and
writes `bare-ACCOUNT.txt`; `Lagrange.Loop.HealthPass.BareCheckout` turns each
line into a `bare:PATH` finding, repaired or not, so a person learns the
cause recurred. Repair first is safe: a loop checkout is always a work tree,
and setting `core.bare = false` changes no file of it.

Alternative: alert only. Rejected: every loop commit fails until a person acts.

## Risks / Trade-offs

- A real bare repository under `~/loops/` would be turned into a non-bare one.
  The loop keeps mirrors under `/srv`, never under `~/loops/`.

## Forward review

### Related changes

Extends keep-the-hosts-git-config-out-of-tests (`testing/FR-1442`, `testing/FR-1443`): the hermetic config moves into the same helper and the new row sits beside `git_init_branch`. Mirrors the kit's own clearing (`testing/FR-1620`).

### Options

Two-way door: a helper, a source row and two host tasks, each removable alone.

### Load and time budget

One `System.delete_env` per variable at VM start; the row is one regex pass per test file line (3253 files read in one run); the collector adds one `git config --get` per loop checkout every run.

### Complexity

O(test files x lines) for the row; O(accounts x checkouts) for the collector, a handful of checkouts per host.

### Resource bounds

No process, file or connection beyond one `git config` and one `runuser` per checkout per collector run.

### Recursion and re-entry

The repair is idempotent: a second run finds `core.bare = false` and does nothing (`deployment/FR-2625/S1`).

### Failure and degraded mode

A repair that fails is written `unrepaired PATH REASON` and still raises the alert; the loop's commits fail as before until a person runs the act line.

### Security and tenancy

The collector repairs as the checkout's account through `runuser`, never as root, so root writes no file in an account's home.

### Public interface

New `Gatehouse.Tests.GitEnv.isolate/0` and `location/0`; `Recorder.attach/0` keeps its contract. New hygiene row name `git_init_bare_pathless`; new finding key `bare:PATH`.

### Observability

The `bare:PATH` alert of the health pass; `loop_checkouts_found_bare` counts them and should stay 0.

### Second and third step

A recurrence names the path; the next step is to name the caller that held `GIT_DIR`, from the collector's journal window.
