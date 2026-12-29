## 1. The run

- [x] 1.1 Write `deployment/FR-550/S1` first in `packages/lagrange_host/test/drift_summary_test.exs`: a git build tree with a git `deps/lagrange` at the pin of `mix.lock`, and a stub `ansible-playbook` (the stub of the `deployment/FR-033/S1` test) that on its first call commits a new head in `deps/lagrange` with a matching pin in `mix.lock` and prints one failed finding, and on its second prints none; red today because the script runs the check once and keeps the first findings. Add a tree that moves on every call: two calls, exit 0, and the summary file of before is untouched. Then in `packages/lagrange_host/priv/ansible/roles/drift/files/product-drift-summarize` read the tree's commit, the `deps/lagrange` commit and the pin before and after `run`, run again once when either commit moved or `deps/lagrange` is not at the pin, and write only a settled run's summary, with `lagrange` the commit the run read and `lagrange_pin` the pin. Ask git for `deps/lagrange` only when `deps/lagrange/.git` exists, since git otherwise answers with the build tree's own commit; without it `lagrange` stays the pin, so `deployment/FR-289/S1` holds. A result given as the fourth argument is never run again. {tier: standard} {tokens: 35000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/drift/files/product-drift-summarize -- the second run is dropped: S1 fails with the first run's finding in the summary
  Oracle: a script that reads the commits only after the run passes `deployment/FR-289/S1` and fails S1 here.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/drift_summary_test.exs`
  Fault-injection: packages/lagrange_host/priv/ansible/roles/drift/files/product-drift-summarize:77 -- the settled check always passes, so the first run counts whatever moved
  Caught-by: packages/lagrange_host/test/drift_summary_test.exs:99 -- "a framework that moves during the check is checked again, and only that run counts"

## 2. The status

- [x] 2.1 Write `deployment/FR-550/S2` first in `packages/lagrange_host/test/lagrange_status_test.exs`, beside the `deployment/FR-289/S2` test: a summary of the tree's own commit with findings, while the live `deps/lagrange` is behind the pin; red today because `drift()` prints `fail drift`. Add the case of a `deps/lagrange` at the pin and a summary whose `lagrange` is another commit: also pending. Then in `drift()` of `packages/lagrange_host/priv/ansible/roles/platform/files/lagrange-status` read the live `deps/lagrange` commit (only when its `.git` exists) and the pin of `mix.lock`, and print the pending `warn drift` line when they differ or when the summary's `lagrange` is not the live commit. The older-than-`DRIFT_HOURS` failure still applies to a tree that is settled. {after: 1.1} {tier: standard} {tokens: 30000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/platform/files/lagrange-status -- the pin comparison is dropped: S2 fails on `fail drift`
  Oracle: a status that compares only the summary's `tree` with the build tree passes `deployment/FR-289/S2` and fails S2 here.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_status_test.exs`
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/files/lagrange-status:134 -- the comparison of `deps/lagrange` with its pin is dropped
  Caught-by: packages/lagrange_host/test/lagrange_status_test.exs:141 -- "a framework behind its pin, or moved since the check, is a pending check"

## 3. The trigger

- [x] 3.1 Extend the `deployment/FR-290/S1` test in `packages/lagrange_host/test/drift_units_test.exs` to ask the rendered path unit for a second `PathChanged=` on `deps/lagrange/.git/HEAD` under the build tree; red today because `packages/lagrange_host/priv/ansible/roles/drift/templates/lagrange-drift.path.j2` watches the tree's own `.git/HEAD` only. Add the line, and say in `packages/lagrange_host/usage-rules/hosts.md` (the `<product>-drift` paragraph) that a pin move starts the check and that an unsettled tree reads as pending. {tier: mechanical} {tokens: 15000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/drift/templates/lagrange-drift.path.j2 -- the new line is removed: the test fails naming the missing path
  Oracle: a template that replaces the first path instead of adding one fails the same test on the tree's `.git/HEAD`.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/drift_units_test.exs test/drift_units_check_mode_test.exs`
  Fault-injection: packages/lagrange_host/priv/ansible/roles/drift/templates/lagrange-drift.path.j2:6 -- the `deps/lagrange/.git/HEAD` line is removed
  Caught-by: packages/lagrange_host/test/drift_units_test.exs:8 -- "a path unit watches the build tree's HEAD and starts the drift service"

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate check-drift-once-the-deploy-tree-settles --strict`. Verify each exits 0. {no-behavior: gate runs} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
