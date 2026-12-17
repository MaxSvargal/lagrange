## Context

Evidence read on 2026-11-12, at `80b45f0a4`:

- Tree verdicts exist for `precommit` only: `run_gate(:precommit, ...)` skips a tree the verdict record holds as `ok` (`packages/gatehouse/lib/gatehouse/gates.ex:1039-1051`) and `record_tree_pass/2` writes it when the working tree is still the tree checked (`gates.ex:603-611`, `testing/FR-1113`).
- The per-step ledger `run_with_ledger/3` skips a step passed on a tree that cannot have changed for it and records only `:ok` and `:warned` rows (`gates.ex:706-753`, `verification/FR-061`, `testing/FR-923`). A green gate removes it (`gates.ex:560`) and `record_commit/3` appends `gate<TAB>commit<TAB>tree` (`gates.ex:666-675`).
- `passed?/3` matches `gate<TAB>commit<TAB>` only (`gates.ex:692-701`, `testing/FR-940`); `mix gatehouse.passed` and the pre-push hook call it (`priv/githooks/pre-push:31-32`).
- `Gatehouse.PassImport.import_pass/5` copies a remote row only when the remote row names the same commit and its tree equals the local one (`pass_import.ex:35-103`, `testing/FR-1111`). There is no export.
- `Gatehouse.Verdicts` keeps one JSON line per verdict keyed by tree, under the checkout's common git directory (`verdicts.ex:1-12`). The staging step reads a `prepush` row for the head's tree and runs the gate in a scratch worktree only when none is recorded, recording no verdict for a run that graded nothing (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:170-245`, `coding-loop/FR-320`).
- `lagrange-prepush` checks out the sha in a free seat's clone and runs `mix prepush` without a lookup (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:159-179`). It already shares the test-pass store across seats by symlinks under `.git/lagrange-test-*` (`lagrange-prepush:136-148`).
- `lagrange-green` writes `failed` on any non-zero exit and skips a sha its file names (`lagrange-green:34`, `:50-57`).
- Step history exists: `Gatehouse.Catches` appends a `gate_step` event per step with status, seconds and tree, and a `step_flake` for a step that failed then passed on one tree (`catches.ex:99-145`, `testing/FR-1083`).
- `Affected.balanced/3` is longest-processing-time-first over one lane's files (`affected.ex:280-300`); `Lanes` applies it per lane directory with a pinned partition count (`lanes.ex:63-64`).
- Landing is one head at a time with a compare-and-swap of the base (`packages/lagrange_loop/lib/lagrange/loop/land.ex:2-30`, `coding-loop/FR-032`). No queue batches heads.
- Quarantine with an owner, a date and a 14-day expiry exists (`packages/gatehouse/lib/gatehouse/tests/quarantine.ex:1-14`, `:190`, `testing/FR-050`), with a flake rate (`flake_rate.ex:71`, `testing/FR-1085`).
- Admission: `Gatehouse.HeavyRun` (`testing/FR-935`), the gate slot pool (`priv/mix/gate_slot.exs`, `testing/FR-1181`), and the draft `keep-the-loop-host-inside-its-memory` (`coding-loop/FR-321`, `deployment/FR-349`).

## Decisions

D1. One key. Every pass record carries the tree; every lookup is by the tree of the commit being judged. `passed?/3` resolves `commit^{tree}` and accepts a ledger row whose third column is that tree, or a verdict record row `{gate, tree, status: "ok"}`. A ledger row of two columns (written before this change) matches by commit, the only fallback. `record_commit/3` and `mix gatehouse.passed.record` also write the verdict record row with the commit, so the alias path of `record-a-pass-from-a-products-own-prepush` gets a tree verdict for free. Alternative: rewrite the ledger as the verdict record alone. Rejected for now: the per-step rows need `inputs` and warnings the verdict row does not hold; the gate row moves, the step rows stay.

D2. Only real verdicts. A verdict is written by the one path that has seen every step end: green, or red with at least one `:failed` step and its finding. `:environment`, `:blocked` without a failed step, a timeout, a signal exit, exit 130 (cancel) and 137 (OOM kill) write nothing. `lagrange-green` writes `failed` only when the exit is 1 (a gate red); any other exit goes to `lagrange-green-failed` with the code and leaves the sha free to prove again. The ledger's step rows already follow the rule (`testing/FR-923`).

D3. One record per product per host. The `loop_host` role links `<clone>/.git/gatehouse` of each seat and the watch's checkout of the same product to one directory (`~/prepush/<repo>.gatehouse`), the same way it links the test-pass store. The pass host is named in the product's `.gatehouse.exs` as `passes: [host: "<ssh-target>:<checkout-path>"]`. Lookups and writes:

| Actor | Before a run | After a green run |
|---|---|---|
| local `mix prepush` / alias | the local record | the local record |
| pre-push hook | local record, else `import` from the pass host by tree | `export` the row to the pass host |
| `lagrange-prepush` | the shared record; a pass exits 0 with no unit | the shared record (through `record_commit/3`) |
| staging step | the shared record (unchanged code, now fed) | the shared record |
| landing batch (D6) | the shared record for the merge tree | the shared record |

`mix gatehouse.passed.import GATE COMMIT --from` matches the remote row by the tree of COMMIT. `mix gatehouse.passed.export GATE COMMIT --to <ssh-target>:<checkout-path>` appends the local row to the remote verdict record with `source: <local host>` by `ssh <target> mix gatehouse.passed.accept` reading the row on stdin, which checks the row's shape and appends it. Git has no post-push hook, so the pre-push hook exports once it has accepted the push; the row is keyed by tree and is read only when a runner holds that tree, so a push that then fails leaves a harmless row. A failed export is named, never fatal. Trust: the host accepts a workstation's pass of the same tree, as the owner asked; the row names its source so a red later on the host can be traced to it. Alternative: carry verdicts as git notes pushed with the branch. Rejected: notes are per commit, the key is the tree, and the mirror's hooks would need to read them.

D4. Order by failure rate over duration. Among steps that are ready together and wait for a slot (`slot: "step"`, `testing/FR-1115`), start the one with the highest `p/t` first, `p` the share of the last 50 graded runs of this gate in which the step failed, `t` the median seconds of its passing runs, both from `gate_step` events. This minimises the expected time to the first failure when steps run one at a time (swapping neighbours `a`, `b` changes it by `t_a * p_b - t_b * p_a`). Fewer than 20 counted runs keeps list order; `p = 0` goes last in list order; `needs` and `after` win. Alternative: a new step history file. Rejected: `gate_step` events already hold status, seconds and tree.

Replay on 2026-12-17, before enabling the ordering. Read the last 50 complete graded prepush runs per checkout. For each run, score only from its preceding 50 runs. Keep steps with fewer than 20 observations in position. Sum recorded step seconds through the first failure on red runs. This serial estimate ignores parallelism, dependencies and queue delays, so it cannot predict elapsed time on a live host.

| Host and log | Runs | Runs with two ranked steps | Red runs | List order, mean seconds | Ranked, mean seconds |
|---|---:|---:|---:|---:|---:|
| dev-server loop, Lagrange | 50 | 18 | 46 | 4486.41 | 4059.59 |
| dev-server prepush, Lagrange | 50 | 41 | 28 | 4377.32 | 3352.54 |
| dev-server loop, RESHER | 13 | 0 | 12 | 3627.72 | 3627.72 |
| dev-server prepush, RESHER | 21 | 0 | 12 | 2629.82 | 2629.82 |
| check-178 prepush, Lagrange | 21 | 0 | 9 | 226.16 | 226.16 |
| check-178 prepush, RESHER | 9 | 0 | 4 | 1760.55 | 1760.55 |

The two loop logs on check-178 each held one run. None of the RESHER logs supported reordering. Retain the existing order there until evidence accumulates. The gate shares the events read for the cheap stage. A run with incomplete or ambiguous step grouping contributes no data.

D5. One pack. All selected files are packed longest-first into `N` bins, `N` the host's test slots (`Gatehouse.HeavyRun` lane slots, sized by the admission of `keep-the-loop-host-inside-its-memory`). A file whose recorded time exceeds `total / N` is split by test name using the recorded per-test times when the module has no shared `setup_all`. Unrecorded files take the median. Alternative: work stealing from a shared queue. Kept as a follow-up.

Implementation review, 2026-12-17. `Gatehouse.Tests.Lanes.affected_lanes/4` already shares a queue across directories. It preserves risk rank, held tags and serial partitions (testing/FR-1243, FR-1360 and FR-1508). D5's static bins would discard these constraints. Compare the actual longest worker against that queue before changing it. Splitting by name still needs evidence that the file has no shared setup.

D6. Landing queue batches. The queue takes up to `k` ready heads, merges them in a throwaway worktree on the base, looks up the merge tree (D1), else runs one prepush there and records it; green advances the base to the merge by the existing compare-and-swap (`land.ex:6-9`). Red bisects: the first half, then the second, down to one head; the culprit returns with its findings. A head that does not merge cleanly leaves the batch. `k` in `1..8` maximises `k / (1 + E[extra runs])` under the red rate `p` of the last 50 graded `handback` verdicts (`E` about `k * p * log2(k)` for small `p`): 8 at `p = 0`, 1 above 0.3.

D7. Platform tests once per platform commit. A product gate step qualifies to move when it asserts platform behaviour, depends only on the pinned platform commit, and a platform test can state the same assertion. The platform runs it and writes a row `{platform_commit, test, status}`; the product's thin check `mix gatehouse.platform.check` reads the row for its pin and fails on a missing or red row, plus one smoke assertion of the contract (the hook protocol version and entry points). RESHER candidates, from its aliases only: `test/hooks/hooks_test.sh`, `approve_flow_test.sh`, `write_gaps_test.sh` (each in `precommit` and `prepush`), and `test/skill_budget_test.sh` only if it checks a platform skill. Task 6.1 confirms by reading them in a RESHER checkout. Product rules (`resher.cleanroom.check`, `resher.lint.*`, `deps.audit`, `sobelow`, `mutants.check`, `resher.coverage` and the like) stay.

RESHER review on 2026-12-17. None of the four checks depends on the platform SHA alone.

| Script | Decision and reason |
|---|---|
| `test/hooks/hooks_test.sh` | Keep in the product. The input is the product's protected paths and hook entry points. Approval command names occur as test data. |
| `test/hooks/approve_flow_test.sh` | Keep in the product. The tested parser and approval policy are the product's shell hooks. |
| `test/hooks/write_gaps_test.sh` | Keep in the product. The fixture exercises local write protection and the rules for published Git refs. |
| `test/skill_budget_test.sh` | Keep in the product. Both the descriptions and the diagnostic threshold come from the consumer. |

There is no test to port for 6.3 from this set. Avoid adding an empty platform check to the consumer. Revisit if ownership of a hook moves to the platform.

D8. Referenced, not restated: host admission by memory and cores belongs to `keep-the-loop-host-inside-its-memory`; flaky quarantine with an owner and an expiry is `testing/FR-050` and needs nothing here; the alias that records no pass is `record-a-pass-from-a-products-own-prepush`.

## Risks

D1 trusts that equal trees give equal results. Inputs outside the tree (the platform pin is in the tree; the lane environment is keyed by `testing/FR-1179`; services and the host's tools are not) can differ; a step whose result depends on them declares `inputs`, which keeps it in the per-step ledger and out of the tree shortcut. D3 lets a workstation's pass stand on the host: a host-only fault (memory, a different Postgres) is caught by the nightly `--nightly` proof, which ignores recorded passes. D2 can leave a tree unproved forever if every run is killed; the inbox item of `coding-loop/FR-322` names the kills. D4 can delay a rarely failing step but never skips one. D6 can attribute a pairwise interaction to the later head; the bisect's last run is that head against the base alone, so the finding names the right lane. D7 leaves a product exposed between pin bumps only if the row is stale, and the row is keyed by commit.

## Measurements

Each requirement has a measurement task that records `MEASURED <date>` in `docs/measurements/2026.md`, with the host and its load. The baseline is the RESHER report of 2026-11-12: three full `prepush` runs on tree `ace632992eb5`. None is taken here.
