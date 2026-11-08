## Why

Each prepush seat clone of each loop account keeps its own gatehouse pass store under `.git`, so every proof starts cold and the `affected` step reruns about 52 minutes of tests. A pass key hashes the contents of the test's closure files, so a pass recorded in one clone holds for any other.

## What Changes

- **The `loop_host` play makes one directory per prepush repository**, `<mirror root>/<repo>.passes`, owned by the mirror owner, group `lagrange_loop_group`, mode 2775, and writes its path to `PREPUSH_PASSES`.
- **`lagrange-prepush` links the seat clone's stores to it** before each run: `.git/lagrange-test-{passes,skipped,failed,durations,steady}` become symlinks to `<repo>.passes/<name>`. A real directory already there is merged into the shared one, then replaced by the link. The run's umask is 002.

## Non-Goals

- Changing gatehouse's store or `Store.prune`.
- Sharing the scan cache or flake-rate runs.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-263`.

## Impact

- `packages/lagrange_host`: `tasks/prepush.yml`, `prepush.env.j2`, `files/lagrange-prepush` and `test/loop_host_prepush_test.exs`.

## Consumers

- The loop host's prepush runs: the second and later proofs of a tree start with the passes the first recorded.
  Cost: one account's `--prune` can drop a pass another still needs (design D3).
  Escape hatch: empty `<repo>.passes/passes` to start every seat cold.
