## Why

A release host keeps one rollback target, `deployed/previous` (`packages/lagrange_host/priv/bin/release.sh:60`). On 2026-11-18 an Axonn deploy cut over and then failed a later check, and `mix host.deploy` told the operator not to deploy again, because a second deploy would move `previous` off the release a rollback needs. One mistake used up the only way back. The owner asked for the host to keep the release before that one too, so it tolerates two mistakes instead of one.

## What Changes

- `release.sh` keeps `deployed/previous-2`, the release before `previous`. A cutover moves `previous` to `previous-2` and the outgoing release to `previous`.
- `release.sh rollback` switches to `previous`, then makes `previous-2` the new `previous`, so a second rollback reaches the release two deploys back. With nothing left it refuses as before.
- `prune` never removes the release `previous-2` names, and a failed in-place restart restores both links.
- `lagrange-status` names `previous-2` in its `release` item.
- `mix host.deploy` after a good cutover and a failed check still exits 3, and now says one more deploy is the last before a rollback, instead of no deploy at all.

## Non-Goals

- A rollback to any older release by name. Five sealed releases stay on disk (`LAGRANGE_KEEP_RELEASES`), and the two links cover the case asked for.
- Rolling forward after a rollback. The release rolled back from is left unlinked; a deploy brings it back.

## Impact

- `packages/lagrange_host/priv/bin/release.sh`, `lagrange-status`, `mix host.deploy`.
- Capability: `deployment` (`FR-200` modified, `FR-428` added).

## Evidence

- `packages/lagrange_host/priv/bin/release.sh`: `switch_to` repoints `previous` at the outgoing release, and `cmd_rollback` reads only `previous`.
- `packages/lagrange_host/lib/mix/tasks/host.deploy.ex`: `@do_not_redeploy`, the warning the Axonn deploy of 13b7d9e31 printed on 2026-11-18.
