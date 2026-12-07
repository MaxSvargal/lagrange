## 1. The bounded log pass (`deployment/FR-2300`)

- [x] 1.1 Write `deployment/FR-2300/S1` first in `packages/lagrange_host/test/loop_host_disk_keeper_test.exs`. Then bound the log step of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-disk-keeper`: a fork-free bash walk lists the log directory and its subdirectories two levels down, leaving out symlinks, checkouts, `.git`, `deps`, `_build` and `node_modules`, and one `find -maxdepth 1` over that list removes the old logs (a `-exec test` per directory made `deployment/FR-1682/S7` time out). Fault-injection plan: drop the checkout test (caught by S1, `wt/old.log` goes and `wt/locked` prints `Permission denied`); walk three levels instead of two (caught by S1, `x/y/z/w/old.log` goes); drop `deps` from the skipped names (caught by S1, `x/deps/old.log` goes). {tokens: 15000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_disk_keeper_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-disk-keeper -- log_dirs dropped the checkout test, so `wt` was walked
  Caught-by: packages/lagrange_host/test/loop_host_disk_keeper_test.exs:191 -- "the log pass removes old logs near the top and never walks a checkout or a build tree"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-disk-keeper -- log_dirs walked three levels (depth 0 to 3, expanding below 3) instead of two
  Caught-by: packages/lagrange_host/test/loop_host_disk_keeper_test.exs:191 -- "the log pass removes old logs near the top and never walks a checkout or a build tree"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-disk-keeper -- log_dirs no longer skipped `deps`
  Caught-by: packages/lagrange_host/test/loop_host_disk_keeper_test.exs:191 -- "the log pass removes old logs near the top and never walks a checkout or a build tree"

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`. Verify each exits 0. {tokens: 5000}
