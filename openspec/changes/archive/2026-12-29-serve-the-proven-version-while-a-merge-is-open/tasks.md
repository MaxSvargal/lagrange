## 1. The commit that stands in

- [x] 1.1 Write `packages/lagrange_hosting/test/lagrange/hosting/stand_in_test.exs` first, on real git workspaces built as `conflicted!/1` of `proven_version_merge_test.exs` builds them: `StandIn.held(root)` gives the conflicted paths while a file holds a marker, and `[]` once it is resolved, when no merge is open, and when a file of an ordinary tree holds a marker; `StandIn.commit(record, root)` gives the proven commit, and `HEAD` when none is proven or the proven one is not in the repository (design D3). Red today: the module does not exist. Then add `packages/lagrange_hosting/lib/lagrange/hosting/stand_in.ex`, moving the marker test out of `proven_version.ex` so both use one function, and `standing/1`, `stand/2` and `unstand/1` for `.slots/standing` in `packages/lagrange_hosting/lib/lagrange/hosting/slots.ex`, written by rename as `serve/2` is. {tier: standard} {tokens: 40000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/stand_in.ex -- the marker test is skipped: the resolved case fails, as the merge still reads as held
  Oracle: a test that asks only `Repository.merging?/1` holds a merge whose files are resolved, and the site never returns to its workspace.
  Verify: `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/hosting/stand_in_test.exs test/lagrange/hosting/proven_version_merge_test.exs`
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/stand_in.ex:17 -- `held/1` returns every conflicted path without the marker test
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/stand_in_test.exs:33 -- "held/1 is empty once the file is resolved, with the merge still open"

## 2. The start

- [x] 2.1 Write `sandbox/FR-1593/S1`, `S2` and `S4` first in `packages/lagrange_hosting/test/lagrange/hosting/serve_proven_while_merging_test.exs`, with the fake mechanism as in `application_failure_test.exs` and the conflicted workspace of 1.1; red today because `MaterializedApp.restart/1` starts the workspace. Read the version from the files of `.slots/a`, not from the call list alone. Then make `start(record)` and `stop(record, :root)` of `packages/lagrange_hosting/lib/lagrange/hosting/materialized_app.ex` follow design D2: check out, seed and start slot `"a"`, write `.slots/standing`, and stop the stand-in with the root. When the checkout or the seed fails, start the root and log it. {after: 1.1} {tier: standard} {tokens: 60000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/materialized_app.ex -- `start(record)` ignores the held merge: S1 fails on the workspace's `mix phx.server`
  Oracle: a start that writes `.slots/serving` passes S1 and moves the site to a slot no publish made; assert that `Slots.serving/1` is still `:root`.
  Verify: `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/hosting/serve_proven_while_merging_test.exs test/lagrange/hosting/materialized_app_slots_test.exs`
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/materialized_app.ex:148 -- `start(record)` ignores the held merge
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/serve_proven_while_merging_test.exs:51 -- "a restart inside an open merge runs the proven commit on the service port"
- [x] 2.2 Write `sandbox/FR-1593/S3` first in the same file, with two more cases: `probe/1` of a live stand-in is `{:running, _}` while the merge is held and `:restart` once it is resolved, and a first publish that adopts the root into slot `"b"` leaves no process in `"a"` and no `.slots/standing`; red today because the readers ask `Slots.serving/1` only. Then point `probe/1`, `ensure_started/1`, `log_tail/2` and the build reading in `materialized_app.ex`, and the log read in `packages/lagrange_hosting/lib/lagrange/hosting/start_repair.ex`, at the slot that runs. {after: 2.1} {tier: standard} {tokens: 50000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/materialized_app.ex -- `probe/1` asks for the root's process while the stand-in runs: the first case fails with `:start`, a second server on a taken port
  Oracle: a restart that starts the root without stopping slot `"a"` passes a test that reads only the start; assert the stop call comes first.
  Verify: `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/hosting/serve_proven_while_merging_test.exs test/lagrange/hosting/materialized_app_test.exs test/lagrange/hosting/materialized_app_stale_test.exs test/lagrange/hosting/materialized_app_self_repair_test.exs test/lagrange/hosting/application_failure_test.exs`
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/materialized_app.ex:533 -- `probe/1` asks for the serving slot's process, the root's, while the stand-in runs
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/serve_proven_while_merging_test.exs:113 -- "a live stand-in reads as running, and as a restart once the merge is resolved"

## 3. The person

- [x] 3.1 Write `sandbox/FR-1594/S1` and `S2` first in the same test file, read through `Lagrange.Hosting.site_facts/2` with a member's scope, and a member of another organization gets `{:error, :not_found}`; red today because the facts hold no `open_merge`. Then add `open_merge` to the type and to both answers of `read/2` in `packages/lagrange_hosting/lib/lagrange/hosting/site_facts.ex` (design D4), and broadcast `SiteFacts.changed/1` when a stand-in starts or ends. Regenerate `packages/lagrange_hosting/api.snapshot` and `usage-rules/api.md` if the public type changes them. {after: 2.2} {tier: standard} {tokens: 30000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/site_facts.ex -- `open_merge` is read from the merge alone, not from `.slots/standing`: S2's published-slot case names a merge the site does not suffer from
  Oracle: facts that name the paths without the commit pass a check on paths only; assert both.
  Verify: `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/hosting/serve_proven_while_merging_test.exs`
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/site_facts.ex:254 -- `open_merge` is read from the merge alone, not from `.slots/standing`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/serve_proven_while_merging_test.exs:215 -- "the site facts of a published slot name no open merge"

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate serve-the-proven-version-while-a-merge-is-open --strict`. Verify each exits 0. {no-behavior: gate runs} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
