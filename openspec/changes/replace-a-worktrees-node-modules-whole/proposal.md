## Why

On 2026-12-08 the RESHER loop runs `dce42e33` and `e6abde12` (change 154) on check host 178 crashed while placing their slot:

```
** (File.Error) could not remove files and directories recursively from "/home/gate/loops/_loop/slots/resher-e2d10ba6/1/assets/node_modules": file already exists
File.rm_rf!/1 <- Gatehouse.OpenSpec.LaneNew.node_modules/3 (lane_new.ex:342) <- Lagrange.Loop.Worktree.warm/3 (worktree.ex:200) <- Worktree.switched/6 <- Runner.place/6
```

`LaneNew.node_modules/3` removes the worktree's `assets/node_modules` with `File.rm_rf!/1` and copies the checkout's in at the same path. Two warms of one slot at once interleave: one removes entries while the other copies them in, the final `rmdir` finds the directory not empty (`ENOTEMPTY`, which Erlang reports as `:eexist`) and the raise ends the run's whole placement. See design.md, Evidence.

## What Changes

- **`testing/FR-2068`: the clone of a worktree's `assets/node_modules` is built under a name of its own and renamed into place, so the directory is replaced whole or left as it was; a concurrent clone into the same worktree is no error, and a clone that fails is a note on stderr, never a raise.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: testing/FR-2068 (added).

## Non-Goals

- No lock and no retry: the rename makes each clone independent of any other writer.
- How two runs came to warm one slot (a take's reclaim of a slot whose taker lived) is `coding-loop/FR-2245`, landed in `take-the-slot-that-holds-the-branch` and not yet deployed on host 178.
- `clone_in/2` (`deps/` and `_build/`) keeps its in-place copy.

## Metric

- Placements failed by a `File.Error` from `LaneNew.node_modules/3` on host 178: 2 runs on 2026-12-08; target 0 in the 7 days after the deploy.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex`.
- `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_node_modules_test.exs`: the tests of this change.
