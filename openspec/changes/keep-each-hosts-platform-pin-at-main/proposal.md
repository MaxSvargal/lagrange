## Why

A host repository converges a host with the `lagrange_host` its `mix.lock` pins. Nothing says when that pin lags
Lagrange `main`, and nothing compares the gate scripts a host runs with `main`:

- `mix host.converge` prints the Lagrange commit it runs from and warns only when that commit is not the `lagrange`
  pin of `mix.lock` (`packages/lagrange_host/lib/lagrange_host/source.ex:65`, printed by
  `packages/lagrange_host/lib/mix/tasks/host.converge.ex:163`). A pin that is weeks behind `main` converges with an `ok`
  row.
- The loop host role records the converge's commit in `/etc/lagrange/lagrange-source`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/source.yml:2`), a file in `/etc` that is rewritten by
  every tag-scoped converge, also one that copies no gate script, and that no gate command prints. The lane gate is
  copied by `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/checkouts.yml:24`; its usage
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:94`) and its seat report (line 214)
  name no revision.
- The host canary builds the products of each landing (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-canary:49`,
  installed by `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/canary.yml:13`) and reads no host's deployed
  revision.

## Evidence

- Orchestrator finding, 2026-11-27 17:30Z: the check host 178's host repository (`check-host-178`) pinned Lagrange at
  `27b006fa4` in `mix.lock` for days. Its deployed `lagrange-lane-gate` lacked the detach queue (`deployment/FR-533`),
  the attached `--wait` (`deployment/FR-560`), the seat report without a compile (`deployment/FR-567`) and the warm Hex
  cache, all on `main`. Nothing reported it: `mix host.converge` warns only when the deps differ from the pin, not when
  the pin lags `main`, and no canary compares a deployed gate with `main`.
- Meanwhile seats, floors and ceilings were tuned by hand on symptoms (exit 75 refusals, cold seats). The pin was bumped
  by hand to `9202109c3` on 2026-11-27.

## What Changes

- **`deployment/FR-1601`: PIN-LAG.** `mix host.converge`, check and real runs, prints one `PIN-LAG` row naming the
  pin, the `main` sha of the pin's remote read with `git ls-remote` (no fetch into `deps/`), the commits behind and the
  commits since the pin that touch `packages/lagrange_host/priv/ansible` (the roles and the gate scripts under
  `roles/loop_host/files`). It never refuses on lag: a hotfix converge goes on.
- **`deployment/FR-1602`: `--follow-main`.** It moves the pin to that `main` sha (the `mix.exs` ref and
  `mix deps.update lagrange`, nothing else) before converging, says so, and converges from the moved pin. The host
  repository's commit stays with the caller.
- **`deployment/FR-1603`: the gate stamp.** The `loop_host` role writes the converged Lagrange commit into
  `lagrange-gate.stamp` beside the deployed `lagrange-lane-gate`, in the task that copies the gate scripts;
  `lagrange-lane-gate` prints it in its usage and in its `heavy seat` report.
- **`deployment/FR-1604`: DRIFT.** The host canary reads the stamp of its own host and of each check host it gates on
  and reports `DRIFT` for a host whose stamp is behind the landed `main` by a commit that touches the roles or the gate
  scripts and landed over 2 h ago.

## Non-Goals

- Moving a host repository's pin by itself, or committing it: `--follow-main` is the caller's choice and the commit is
  theirs. Product pins: `raise-a-consumers-pin-after-a-green-platform-main` and
  `raise-a-lagging-product-pin-from-the-steward`, which raise a product's pin, not a host repository's.
- Refusing a converge or a gate run on lag.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1601` to `deployment/FR-1604`.

## Metric

- Days a check host runs gate scripts behind a `main` commit that changed them, unreported: 0 after this change (several
  days to 2026-11-27).

## Impact

- `packages/lagrange_host/lib/lagrange_host/source.ex` and `packages/lagrange_host/lib/mix/tasks/host.converge.ex`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/`: `defaults/main.yml`, `tasks/checkouts.yml`,
  `files/lagrange-lane-gate`, `files/lagrange-canary`, `templates/lagrange-canary.service.j2`.
- Tests in `packages/lagrange_host/test/`. Package `lagrange_host`. No app, resource or new module.
