## Why

On 2026-12-05 at 04:57Z `refs/heads/green` of the Lagrange mirror on the loop host 217 stood at `4e546820f2` (a train merge of 2026-12-04 00:11Z) while `main` stood at `46e4523dd0`, 1703 commits and about 28 hours ahead. Every one of those commits reached `main` through `lagrange-trainq`, which pushes `main` only after a green `prepush` of the exact train tree (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq:171`), but the train never moves green. Green moves only on the nightly whole proof (`deployment/FR-258`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:89`), and the six newest `green-full` rows of repo `lagrange` in `/var/lib/lagrange/verdicts/stream.jsonl` are all red (`f428e1fa98`, `f2d2c2cffa`, `57be795e86`, `46282fbd4c`, `eb29268342`, `43b97bdc2a`; the last failed 2026-12-05 03:05-03:26Z, log `/home/loop/loops/logs/prepush-43b97bdc.log`). So a tree that passed its prepush minutes ago is not green, and every consumer of green (loops, stable tags, deploys) reads a day-old tree.

`alert-when-green-stays-behind-main` (`coding-loop/FR-1648`) only raises an alert when this happens; it does not move green. `Lagrange.Loop.Land` already pushes green with main on a prepush landing (`coding-loop/FR-600`); the train path has no such step.

The owner approved this draft in chat on 2026-12-05: "Accept everything. Launch it."

## What Changes

- **`deployment/FR-1950`: a train that pushes main after a green prepush of its exact tree moves green to that commit.** After its main push succeeds, `lagrange-trainq` moves the mirror's `refs/heads/green` to the pushed commit with a compare-and-swap `update-ref` against the green it read, only when the pushed commit's tree is the tree its green prepush judged and the old green is an ancestor of the pushed commit. It records one `green-move` row (repo, old and new sha, `by=train`, train name) in the verdict stream. A red gate, a tree mismatch (a pipelined or rebuilt base), a green that is not an ancestor, or a lost compare-and-swap leave green where it is and log one line naming the reason.
- The nightly proof of `deployment/FR-258` is unchanged and still moves green on its pass.

## Non-Goals

- The alert of `coding-loop/FR-1648` (`alert-when-green-stays-behind-main`); it stays as the safety net when trains stop.
- Proving green on the check host (`prove-green-only-on-the-check-host`) and publishing verdict notes (`publish-gate-verdicts-on-the-mirror`); this change reads the train's own gate result, not a published note.
- Making the nightly whole proof pass; its reds are tracked separately.
- Moving green backward, or onto a commit no prepush judged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-1950` (added).

## Metric

- Hours `main` stays ahead of green, read at each check-in. Baseline: 28 h on 2026-12-05 (1703 commits). Target: under 2 h on any day a train lands. Falsified by a landed train whose pushed commit is not green within one train cycle with no logged reason.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq`: one step after a successful main push.
- New test `packages/lagrange_host/test/loop_host_trainq_green_move_test.exs` over a bare fixture mirror.

## Consumers

- Loops, stable tags and staging deploys that take `green` (standing grant 4 as changed on 2026-11-08).
