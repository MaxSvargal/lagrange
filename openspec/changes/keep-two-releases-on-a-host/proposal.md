## Why

(Evidence: `## Evidence` below; code in `packages/lagrange_host/priv/bin/release.sh`.)

The owner, 2026-12-06 (translated): "I agree with all the proposals, take them all into specs and implementation." The proposal was to keep two releases of a product on a host, not five.

Measured on production host 130 on 2026-12-06 (read only): the disk is 119G with 1.7G free. `/opt/reelsberry` holds build 2.4G, deployed 2.0G and releases 1.4G; `/opt/axonn` holds build 2.1G and deployed 1.6G. Both products run live.

What the three trees hold, read from `packages/lagrange_host/priv/bin/release.sh` at `7fcecedd18`:

- `releases/<sha>` is the staged copy the build stage leaves. `seal` copies it into `deployed/<sha>` and checks the digest, and nothing reads the staged copy again; but `prune_dir` pins every sha the links name, so the staged copy of the current, previous and previous-2 releases stays, a duplicate of `deployed/`. The staged copy is owned by the build account, which the deploy account cannot remove (`prune_dir` warns "left in place").
- `deployed/` keeps `current`, `previous`, `previous-2` and the two slot links: three releases, from `keep-two-rollback-targets` (approved, 2026-11-18), after one deploy used up the only rollback target.
- `/opt/<product>/build` is the build account's checkout; its `_build` holds every env a build or a test ever compiled, and nothing removes the ones the next build does not use.

## What Changes

- **A host keeps the serving release and one previous (`deployment/FR-2046`).** `release.sh` drops `previous-2`: a cutover makes the outgoing release `previous` and the deploy prunes every deployed release no link names. Rollback to `previous` keeps working; a second rollback is refused as before `keep-two-rollback-targets`.
- **A successful deploy tidies after itself.** A new `release.sh tidy`, run as the build account at the end of a successful `deploy.sh`, removes every staged `releases/<sha>` whose sealed copy exists in `deployed/` and every `_build/<env>` in the build tree outside the product's `LAGRANGE_BUILD_ENVS` (default `prod`).
- **A tidy that fails never fails the deploy.** It logs a warning and the deploy exits as it would have.

## Non-Goals

- Removing a product from a host: both products run live; the change never removes `/opt/<product>`, `deployed/current`, a slot's release or the previous release.
- The build tree's `deps` and the `_build/<env>` of the envs in `LAGRANGE_BUILD_ENVS`: they keep the next build incremental.
- Journal and syslog size (`quiet-the-host-logs`).
- `LAGRANGE_KEEP_RELEASES` and `LAGRANGE_KEEP_STAGED` stay as the way to keep more.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-2046`.

## Impact

- `packages/lagrange_host`: `priv/bin/release.sh` (`previous-2` removed, `tidy` added), `priv/bin/deploy.sh` (calls `tidy` as the build account after a good cutover), `lagrange-status` (names one previous), `mix host.deploy` wording, tests.
- Apps: lagrange_host.
- Supersedes in part the approved `keep-two-rollback-targets` (`deployment/FR-428` and its reword of `deployment/FR-200`); see design, Related changes.

## Consumers

- Axonn and Reelsberry on host 130 and any host deployed with `mix host.deploy`: one fewer release and no staged duplicates.
  Cost: after a failed check on a good cutover, a second deploy before a rollback loses the rollback target (the pre-`keep-two-rollback-targets` rule returns).
  Escape hatch: `LAGRANGE_KEEP_RELEASES=1` keeps one extra unlinked release.

## Evidence

- Measured on production host 130, 2026-12-06, read only: disk 119G, 1.7G free; `/opt/reelsberry` build 2.4G, deployed 2.0G, releases 1.4G; `/opt/axonn` build 2.1G, deployed 1.6G.
- `release.sh:63-64` defaults `KEEP` and `KEEP_STAGED` to 0 already, so the release-count rule is `prune_dir`'s pinning of the three links; the staged copies are pinned with them.
