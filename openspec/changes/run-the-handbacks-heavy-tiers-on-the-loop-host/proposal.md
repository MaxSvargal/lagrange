## Why

On 2026-11-12 `mix gatehouse.handback` on the operator's workstation ran the
whole prepush gate, Axonn canary included, for 45 minutes. It held the
workstation's single heavy-run slot, the TCP-port lock of
`Gatehouse.HeavyRun` (`@port 47_047`, `heavy_run.ex:22`; `Gates.main/3` takes
it for every prepush, `gates.ex:501`), so every lane's `mix precommit` that
needed a heavy step waited behind it.

The handback's checks are one fixed command, `mix gatehouse.run prepush
--json` (`handback.ex:227`), run in the throwaway trial-merge worktree. The
loop host already has the path built for heavy tiers: `lagrange-prepush
BRANCH SHA` starts a prepush in a free seat's clone and its exit file says
the result (`lagrange-prepush`, header comment), and `mix gatehouse.passed.import
prepush COMMIT --from TARGET:PATH` records a pass proven there
(`gatehouse.passed.import.ex`, `testing/FR-1111`). Nothing joins them to the
handback.

## What Changes

- **The handback's local run is the fast tiers** (`testing/FR-1210`). With a
  loop host configured, `mix gatehouse.handback` runs the trial merge, the id
  renumbering, the spec checks and the prepush steps that are not heavy, and
  never takes the workstation's heavy-run slot.
- **The heavy tiers run on the host** (`testing/FR-1211`). The handback
  starts `lagrange-prepush BRANCH SHA` for the merged commit, waits on its exit
  file, imports the pass with `mix gatehouse.passed.import`, and records the
  verdict only when both halves passed. An unreachable host leaves the verdict
  `pending-heavy`, naming the exact commands to run later.

## Non-Goals

- Changing what the prepush gate contains or which steps are heavy.
- Pushing the lane branch to the mirror by itself where a person must do it:
  the handback names the push when the host cannot see the commit.

## Capabilities

### Modified Capabilities

- `testing`: adds `testing/FR-1210` and `testing/FR-1211` next to
  `testing/FR-1034`.

## Impact

- `packages/gatehouse`: `Gatehouse.Handback` (`command/0`, `handback.ex:227`),
  `Gatehouse.PassImport`, a loop-host setting in `.gatehouse.exs`.
- Ids `testing/FR-1210` and `testing/FR-1211` were reserved with
  `mix gatehouse.openspec.id_next`.

## Consumers

- RESHER: through `packages/gatehouse/lib/gatehouse/handback.ex`, a handback no longer blocks the workstation.
  Cost: a handback needs the host's seat; with the host down it ends
  `pending-heavy`, not green.
  Escape hatch: the setting absent keeps today's full local run.
- Axonn, Reelsberry: the same.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.

## Evidence

- 2026-11-12: one handback ran 45 minutes holding the workstation's
  heavy-run slot; lanes' precommits queued behind it.
