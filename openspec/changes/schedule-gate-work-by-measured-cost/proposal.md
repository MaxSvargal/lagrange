## Why

On 2026-11-12 the owner asked to apply the gate best practices, standardised into one rule: **a gate verdict is a fact about a tree.** The same day RESHER ran its full `prepush` three times on one tree, as the RESHER orchestrator reported: once locally on `67ba0cb` (a pass recorded, tree `ace632992eb5`); again by the server watch's staging step on the same tree; and a third time because a commit-message reword of the next commit, same tree, was not accepted by the push hook. Each run is about 30 steps.

Three gaps cause it, each in code:

- **The push gate looks up by commit.** `Gatehouse.Gates.passed?/3` matches the row prefix `gate<TAB>commit<TAB>` (`packages/gatehouse/lib/gatehouse/gates.ex:1378-1387`, `testing/FR-940`) although `record_commit/3` writes the tree in the same row (`gates.ex:666-675`). `Gatehouse.PassImport.check_row/5` matches the commit too (`pass_import.ex:86-103`, `testing/FR-1111`). Only `precommit` is a tree verdict (`gates.ex:515-527`, `:603-611`, `testing/FR-1113`).
- **A prepush pass never reaches the record the host reads.** A green prepush writes `_build/prepush.passed` only; the verdict record (`Gatehouse.Verdicts`, `verdicts.ex:1-12`, `testing/FR-1033`) gets a `prepush` row only from the staging step (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:174-213`). `lagrange-prepush` checks nothing before it runs (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:166-176`), and each seat's clone has its own record.
- **A killed run is cached.** `lagrange-green` writes `failed` for any non-zero exit, a cancel (130) or an OOM kill included, and never proves that sha again (`lagrange-green:34`, `:50-57`).

## What Changes

One standard in `testing`, six requirements. Each practice is marked exists, extend or new:

| Practice | State | Where |
|---|---|---|
| (a) passes looked up by tree, commit only as fallback | extend | `testing/FR-1217`; extends `testing/FR-940`, `FR-1111`, `FR-1113` |
| (b) one prepush per tree across hosts, import and export | extend | `testing/FR-1218`; extends `testing/FR-1111`, `coding-loop/FR-320` |
| (c) only real verdicts cached | extend | in `testing/FR-1217`; extends `testing/FR-923` (ledger keeps passes only, `gates.ex:748-753`) and `coding-loop/FR-320` (`staging.ex:227-245`) |
| (d) step order by failure rate over duration | new | `testing/FR-1219`; reads the existing `gate_step` events (`catches.ex:99-131`) |
| (e) one LPT pack across all workers | extend | `testing/FR-1220`; `Gatehouse.Tests.Affected.balanced/3` packs one lane (`affected.ex:280-300`) |
| (f) landing queue batching with bisection | new | `testing/FR-1221`; today one head at a time (`land.ex:2-12`, `coding-loop/FR-032`) |
| (g) admission by a host memory and CPU budget | referenced | `keep-the-loop-host-inside-its-memory` (`coding-loop/FR-321`, `deployment/FR-349`) over `Gatehouse.HeavyRun` (`testing/FR-935`) and the gate slot pool (`testing/FR-1181`); not restated |
| (h) flaky quarantine with an owner and an expiry | exists | `testing/FR-050` (`Gatehouse.Tests.Quarantine`, owner and date, 14 days, `quarantine.ex:1-14`, `:190`); flakes `testing/FR-1083` (`catches.ex:130-145`), rate `testing/FR-1085` (`flake_rate.ex:71`) |
| (i) platform behaviour tested once per platform version | new | `testing/FR-1222` |

Also existing and kept: the affected-test selection (`Gatehouse.Tests.Affected`, `Gatehouse.Tests.Closure`), the per-step ledger (`run_with_ledger/3`, `gates.ex:706-746`, `verification/FR-061`, `testing/FR-923`), the pass import (`mix gatehouse.passed.import`), the host's `lagrange-prepush` seats and the watch's staging prepush (`coding-loop/FR-320`), and the read-only-steps chain (`testing/FR-1115`, `FR-1116`, `FR-1117`).

The product alias that records no pass is covered by the draft `record-a-pass-from-a-products-own-prepush` (`testing/FR-1226` to `FR-1228`); this change depends on its result (an alias run records a pass) and does not repeat it.

## Note on the three read-only-steps changes

`run-the-gate-steps-beside-the-suites` (`testing/FR-1115`), `run-the-read-only-gate-steps-side-by-side` (`testing/FR-1116`) and `run-the-read-only-gate-steps-beside-the-writers` (`testing/FR-1117`) each have an approved `contract.yaml` and ticked tasks; approved text is not edited, so they stay as they are. The order of `testing/FR-1219` applies to the steps they let run together.

## Non-Goals

- Changing what any step checks, the summary order or the exit code.
- Restating host admission: `keep-the-loop-host-inside-its-memory` owns it.
- Moving the staging prepush out of the watch unit (named a non-goal there too).
- Selecting fewer tests in `precommit` than the product already does (`mix test --stale` in RESHER).
- Moving a product's own rules (cleanroom, dashes, coverage, mutants, sobelow, `deps.audit`) to the platform.

## Impact

- gatehouse: `Gatehouse.Gates` (`passed?`, `record_commit`, order), `Gatehouse.Verdicts`, `Gatehouse.PassImport`, `mix gatehouse.passed`, a new `mix gatehouse.passed.export`, `priv/githooks/pre-push`, `Gatehouse.Tests.Affected`, `Gatehouse.Tests.Lanes`, a platform row reader `mix gatehouse.platform.check`.
- lagrange_loop: `Lagrange.Loop.Staging` reads the shared record; `Lagrange.Loop.Land` gets the batch.
- lagrange_host: the `loop_host` role links each seat's verdict record to one per product, `lagrange-prepush` skips a passed tree, `lagrange-green` caches no ungraded run.
- RESHER: `.gatehouse.exs` names the pass host; its `mix.exs` hook tests move by its own change after the pin moves.
- Metric: `prepush` runs per distinct tree landed (today 3 for `ace632992eb5`), then time to first failure, worker makespan gap and prepush runs per landed head. Each measurement task records `MEASURED <date>`.
