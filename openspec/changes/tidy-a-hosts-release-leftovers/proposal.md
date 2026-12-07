## Why

(Evidence: `## Evidence` below; code in `packages/lagrange_host/priv/bin/release.sh`.)

The owner, 2026-12-06 (translated): "I agree with all the proposals, take them all into specs and implementation." The proposal was to stop a host's product trees holding what no release reads.

Measured on production host 130 on 2026-12-06 (read only): the disk is 119G with 1.7G free. `/opt/reelsberry` holds build 2.4G, deployed 2.0G and releases 1.4G; `/opt/axonn` holds build 2.1G and deployed 1.6G. Both products run live.

- `releases/<sha>` is the staged copy the build stage leaves. `seal` copies it into `deployed/<sha>` and checks the digest, and nothing reads the staged copy again; but `prune_dir` pins every sha the links name, so the staged copy of the current, previous and previous-2 releases stays, a duplicate of `deployed/`. The staged copy is owned by the build account, which the deploy account cannot remove (`prune_dir` warns "left in place").
- `/opt/<product>/build` is the build account's checkout; its `_build` holds every env a build or a test ever compiled, and nothing removes the ones the host's CI and builds do not use.

The rollback depth stays as it is: the owner's 2026-11-18 request in `keep-two-rollback-targets` (`deployment/FR-428`, `previous` and `previous-2`) stands.

## What Changes

- **A successful deploy tidies after itself (`deployment/FR-2046`).** A new `release.sh tidy`, run as the build account at the end of a successful `deploy.sh`, removes every staged `releases/<sha>` whose sealed copy exists in `deployed/`, and every `_build/<env>` in the build tree outside the envs the host's own CI and builds use (default `prod` and `test`).
- **A tidy that fails never fails the deploy.** It logs a warning and the deploy exits as it would have.

## Non-Goals

- Rollback depth: `previous` and `previous-2` stay (`keep-two-rollback-targets`).
- Removing a product from a host: both products run live; the change never removes `/opt/<product>`, `deployed/`, a slot's release or a rollback target.
- The build tree's `deps` and the `_build/<env>` of the kept envs: they keep the next build incremental.
- Journal and syslog size (`quiet-the-host-logs`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-2046`.

## Impact

- `packages/lagrange_host`: `priv/bin/release.sh` (`tidy`), `priv/bin/deploy.sh` (calls `tidy` as the build account after a good cutover), tests.
- Apps: lagrange_host.

## Consumers

- Axonn and Reelsberry on host 130 and any host deployed with `mix host.deploy`: no staged duplicates and no stale envs in the build tree.
  Cost: the first build after a tidy compiles a removed env cold, only for an env the host did not list.
  Escape hatch: list the env in the host's product settings.
- A Lagrange-hosted guest product deployed through `deploy.sh`: the same tidy.
  Cost: none.
  Escape hatch: the same.

## Evidence

- Measured on production host 130, 2026-12-06, read only: disk 119G, 1.7G free; `/opt/reelsberry` build 2.4G, deployed 2.0G, releases 1.4G; `/opt/axonn` build 2.1G, deployed 1.6G.
- `release.sh:63-64` defaults `KEEP` and `KEEP_STAGED` to 0 already, so the staged copies stay only because `prune_dir` pins the shas the links name.
