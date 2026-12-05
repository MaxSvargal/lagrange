## Why

`mix gatehouse.run` exits 75 when a step ended for the environment, not the tree: disk, read-only, docker or a heavy run that never answered (`packages/gatehouse/lib/mix/tasks/gatehouse.run.ex:19`, `testing/FR-1059`). The plugin's background gate does not read that: a run with a non-zero status and no failed step gets a made-up failed row, `mix gatehouse.run precommit` with the log's last line (`packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-worker.sh:94`), appended as `status: "failed"` (`packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-worker.sh:100`). The next commit on top is then refused for a red no edit can fix.

Lane shadowcopy-1125 met it on its base, and lane ciroute-1125 on a routed run: "exit 75 after a seat line (a lost run that never answered) was recorded as the commit's red and refused the next commit" (`~/orch/ciroute-1125.md:26`). The ciroute fix (`judge-an-agents-commit-on-the-check-host`, on lane branches only) covers the routed path; the local background gate keeps the made-up row. `record-one-verdict-per-tree` (`gates/FR-048`) says the runner writes one row per run but names only `ok` and `failed`.

## What Changes

- `gates/FR-1584`: a run that exits 75, or any non-zero status with no failed step, records `status: "environment"` with the run's kind and log, never `failed`. A commit on top of a tree whose last row is `environment` is not refused; the commit hook prints the kind and that the tree has no verdict yet.
- A run whose only finding is `could not compile dependency` and which names no failed step of the tree's own code is recorded as `environment` with kind `deps` (lane rspgmax2-1125 had to `git commit --amend` past such a row). A named failing test or check stays `failed`.
- The background gate runs the tree once more after an `environment` row, when the kind is not `disk`; a second `environment` row stays as it is.
- A non-zero run with no failed step and no exit 75 (a crash of the runner) is recorded as `environment` with kind `runner`, so the commit's author sees it is not the tree's red.

## Non-Goals

- Fixing the environment; the kind names what to fix.
- The 178 lane gate's verdict; it already reports exit 75 to its caller.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-1584` added; it adds the `environment` status to the rows of `gates/FR-048`.

## Impact

- `packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-worker.sh`, the commit hook's verdict reader (`precommit.sh`, `gate-lib.sh`), `Gatehouse.Verdicts` readers that count `failed` rows.
