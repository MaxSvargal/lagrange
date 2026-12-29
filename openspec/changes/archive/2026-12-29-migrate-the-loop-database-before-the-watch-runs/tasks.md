## 1. Already on main

- [x] 1.1 On main since 376d41ef1d (`coding-loop/FR-2059`): a starting loop command applies the pending loop migrations (`migrate_pending!/0` in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`, checked by `start_migrates_test.exs`), so the watch no longer meets an old schema. {no-behavior: a record of landed work; no code changes here}
