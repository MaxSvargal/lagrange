## 1. The forward (target: no forced update of public main)

- [x] 1.1 Write first `packages/lagrange_host/test/loop_host_forward_fast_forward_test.exs` for `deployment/FR-1935/S1`, `S2` and `S3`, rendering `templates/post-receive.j2` for a Lagrange and a RESHER row and running it against two bare repositories; S2 and S3 are red on the base, whose refspec forces every head. Then change the push refspec and the porcelain read in `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2` (design D1). Verify `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_forward_fast_forward_test.exs` passes and `shellcheck` on the rendered script is green. {tokens: 30000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:156 -- a refusal is recorded as ok (run 2026-12-29)
  Caught-by: packages/lagrange_host/test/loop_host_forward_fast_forward_test.exs:85 -- "a public main that moved is never overwritten"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:130 -- `+refs/heads/*` without the two exclusions (run 2026-12-29)
  Caught-by: packages/lagrange_host/test/loop_host_forward_fast_forward_test.exs:85 -- "a public main that moved is never overwritten"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:155 -- a refused update writes nothing to `forward.state` (run 2026-12-29)
  Caught-by: packages/lagrange_host/test/loop_host_forward_fast_forward_test.exs:85 -- "a public main that moved is never overwritten"
  The suite ran green (3 passed) on macOS on 2026-12-29, not on the check host. Until that day the first of these tests could not run: it handed its input to `System.cmd/3` by an option that does not exist.

## 2. Public commits into the trunk (target: public_only_commits 0 within 24 hours)

- [x] 2.1 Write first `packages/lagrange_loop/test/lagrange/loop/public_ahead_test.exs` for `deployment/FR-1936/S1` to `S3` with a fixture mirror, a fixture public repository and the inbox of the loop store; red on the base, whose watch reads no public ref. Then add the public check to the watch tick through `Lagrange.Loop.Git` and `Lagrange.Loop.Inbox` (design D2). Verify `cd packages/lagrange_loop && mix test test/lagrange/loop/public_ahead_test.exs` passes. {after: 1.1} {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:3098 -- the train branch is pushed at every tick (run 2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/public_ahead_test.exs:72 -- "public commits open one item and one train branch"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:3041 -- a failed fetch opens an item (run 2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/public_ahead_test.exs:106 -- "a failed public fetch is recorded, not an item"
  The suite ran green (3 passed) on macOS on 2026-12-29, not on the check host.

## 3. Gates and measurement

- [x] 3.1 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate forward-main-to-the-public-repository-by-fast-forward-only --strict`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
- [x] 3.2 {needs: host dev1} Before the forward key of `forward-each-mirror-as-declared` task 5.1 is installed, run `git merge-base --is-ancestor 52a94f57d main` in `/srv/git/lagrange.git` and the same for RESHER's public head in `/srv/git/resher.git`; after one week of forwards record `public_only_commits` per day and the forced updates of `main` in `forward.log` in design.md `## Evidence` as MEASURED against 408 and 0. {after: 3.1} {no-behavior: a measurement} {tokens: 5000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
