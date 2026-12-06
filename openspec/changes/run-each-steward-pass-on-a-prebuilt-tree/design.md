## Context

The converge keeps the steward's checkout on the mirror's branch and compiles it as the steward when HEAD or `mix.lock` moved (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward_checkout.yml:1`). Three timers run `mix` in that checkout as the steward: `lagrange-steward` (5 minutes), `lagrange-health` (2 minutes) and `lagrange-waste`, each through `/bin/sh -lc 'exec mix ...'`. Each `mix` start checks the build and may compile, holding Mix's build lock of `_build`, so the three queue on one another. `lagrange-as` (`deployment/FR-076`) sets `MISE_STATE_DIR` and `MISE_CACHE_DIR` under the account's home (`packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2:53`); the units bypass it, so mise writes a cache it cannot write.

## Decisions

### D1. The converge builds, the passes only run

The converge's compile step writes to `_build/steward-<HEAD>` (`MIX_BUILD_PATH`) and keeps the newest two such directories. The units set `MIX_BUILD_PATH` to the directory of the checkout's HEAD in their environment file and start the task without compiling or checking deps (Mix's `--no-compile --no-deps-check` on `app.start`), so no pass takes the build lock. `ExecCondition` refuses to start a unit whose build directory is missing, with one line naming it; the health pass's failed-unit check (`coding-loop/FR-1616`) reports it.

### D2. Through `lagrange-as`

`ExecStart` and `ExecCondition` become `lagrange-as -n <account> mix ...`, the helper the role already installs, so the account's mise state and cache are its own. The units keep `User=` for systemd's accounting; `lagrange-as` with the same account changes only the environment.

## Risks / Trade-offs

- A pass between a fetch that moved the checkout and the next converge runs the build of the old HEAD's directory until the converge builds the new one. The checkout moves only at a converge, so both move together.

## Migration Plan

Converge each loop host.

## Open Questions

None.

## Forward review

### Related changes

- `run-the-steward-wherever-the-fleet-runs-loops`: the same units, placed by the fleet.
- `print-no-command-line-in-a-build-lock-wait`: how a build-lock wait is shown; this draft removes the steward's waits.

### Options

Two-way door: A separate checkout per timer: rejected, three compiles for one tree.

### Load and time budget

No compile at pass time; one compile per converge that moved HEAD.

### Complexity

Template and converge changes only.

### Resource bounds

Two build directories of the steward's checkout kept.

### Recursion and re-entry

None.

### Failure and degraded mode

A missing build: the unit does not start and the health pass names it.

### Security and tenancy

Unchanged: the same account, no new key.

### Public interface

None.

### Observability

The `ExecCondition` line; the health pass's failed-unit alert.

### Second and third step

The other timers of the role that run `mix` as an account (trainq, canary) can take the same prebuilt route.

### Grounding

`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-steward.service.j2:11`,
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward_checkout.yml:1`,
`packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2:53`.
