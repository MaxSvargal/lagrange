## Why

`mix gatehouse.lane.new` (`testing/FR-1109`) clones the invoking checkout's `deps/` and `_build/` into a new lane worktree, but not `assets/node_modules`. A product with Phoenix assets (Playwright, Tailwind plugins) then fails `mix prepush` in the new worktree until someone runs `npm ci` by hand. The loop prepares worktrees for the finish gate the same way (`Lagrange.Loop.Worktree.create/5`, the base worktree of `Lagrange.Loop.Preflight`) and has the same gap.

## What Changes

- **A lane worktree gets `assets/node_modules`.** `Gatehouse.OpenSpec.LaneNew` clones the invoking checkout's `assets/node_modules` copy-on-write like `deps/`. When the checkout has none and the new tree holds `assets/package-lock.json`, it runs `npm ci` in `assets`. A missing `npm` or a failed install is a note on stderr; the lane is created anyway.
- **The loop uses the same helper.** `Lagrange.Loop.Worktree.create/5` and the base worktree of the preflight call `LaneNew.node_modules/3` with the loop checkout as the source.

## Non-Goals

- Any option or configuration for the install command or the directory.
- Reinstalling `node_modules` in a worktree that already has them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1184` states the behaviour; `testing/FR-1109` (in `prepare-a-worktree-once-per-lock`) is untouched.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex`
- `packages/lagrange_loop/lib/lagrange/loop/worktree.ex`
- `packages/lagrange_loop/lib/lagrange/loop/preflight.ex`

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/worktree.ex` (the loop, run by Axonn, Reelsberry and RESHER on a product with `assets/`): its lane and loop worktrees get
  `node_modules` without a hand-run `npm ci`.
  Cost: one copy-on-write clone per worktree, or one `npm ci` when the checkout has none.
  Escape hatch: none needed; a failed or missing `npm` is a note and the worktree is created.
- Reelsberry, RESHER: a product without `assets/` sees no change.
  Cost: none.
  Escape hatch: none needed.
