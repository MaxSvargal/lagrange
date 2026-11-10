## 1. Restart orphaned changes

- [ ] 1.1 Write `coding-loop/FR-015/S4` to `S7` first in `packages/lagrange_loop/test/lagrange/loop/watch_orphan_test.exs` through `Lagrange.Loop.Watch.tick/2` and `run_loop/4`; red on `main`. Then have `Watch` compute the changes a code loop ran, loops refused at another base commit than the one read aside, without those whose every loop has an `orphaned` event, fewer than three; pass the newest such loop's existing branch by change as `:from`, record it in `watch_started` as `resumed`, and open an `orphaned` inbox item to the person for a change orphaned three times. Give `Runner`'s `:from` a map clause of branch by change. Verify S4 to S7 and `watch_test.exs`, `worktree_test.exs` unedited. Oracle: a ran set that keeps every orphaned change fails S4; one that drops a change with any orphaned loop fails S5; a limit compared with `>` fails S6; counting every refused loop as run, or none, fails S7.

## 2. Gates

- [ ] 2.1 Run `mix lagrange.loop rehearse resume-a-loop-a-watch-restart-orphaned`, `mix precommit`, `mix openspec.check` and `openspec validate resume-a-loop-a-watch-restart-orphaned --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
