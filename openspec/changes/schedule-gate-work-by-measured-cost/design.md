## Context

Evidence read on 2026-11-12, at `329bb497a`:

- `Gatehouse.Gates.run/2` starts a step once the steps it `needs` and the one listed before it (`after`) are done; ready steps run side by side (`packages/gatehouse/lib/gatehouse/gates.ex:55-87`). Three approved changes already moved most waiting out of the list: `testing/FR-1115`, `FR-1116`, `FR-1117`.
- A `Result` holds `seconds` and `peak` (`result.ex:3`). `Gatehouse.Verdicts` records one row per verdict with failed steps only (`verdicts.ex:2-12`). Test file times are kept as medians of the last samples (`packages/gatehouse/lib/gatehouse/tests/store.ex:72-118`), per test name too (`store.ex:121-133`).
- `Affected.balanced/3` is already longest-processing-time-first over a lane's files, unrecorded files at the median (`affected.ex:280-297`); `Lanes.affected_lanes/3` applies it per lane directory with a pinned partition count (`lanes.ex:812-858`, `:893-900`).
- Admission: `Gatehouse.GateSlot` (a pool of ports, `gate_slot.exs:60-71`), `Gatehouse.HeavyRun` seats and slots (`heavy_run.ex:1-103`). `Gatehouse.Budget` knows the bytes a unit takes at its peak from the `unit:<kind>` baseline (`budget.ex:154-159`) and a reserve (`budget.ex:146-152`).
- `Lagrange.Loop.Land.land/5` grades one rebased head per landing and grades again after a lost swap (`land.ex:2-12`, `:30-35`).
- `Gatehouse.Tests.Closure` selects tests from string and module references and a `closure: :tree` tag (`packages/gatehouse/lib/gatehouse/tests/closure.ex:2-10`). `Gatehouse.CompileConnected` already shells out to `mix xref graph` (`compile_connected.ex:44-70`).
- `mix test --stale` is RESHER's `precommit` test step (`/Users/maxsvargal/Documents/Projects/resher-wt/land-1112c/mix.exs:232`) and `cmd mix test` is the push gate's (`:256`).

## Decisions

D1. Order by failure rate over duration. Among steps that are ready together and wait for a slot (`slot: "step"`, `testing/FR-1115`), start the one with the highest `p/t` first, `p` the share of the last 50 runs of this gate in which the step failed, `t` the median seconds of its passing runs. This is the order that minimises the expected time to the first failure when steps run one at a time (an exchange argument: swapping neighbours `a`, `b` changes the expected time by `t_a * p_b - t_b * p_a`). It changes nothing for steps that all start at once. With fewer than 20 recorded runs a step keeps its list order. A step with `p = 0` goes last, among equals in list order, and an `after:`/`needs` edge always wins. The history is a new line per step per run in `gatehouse/steps.jsonl` beside `verdicts.jsonl`, written by the gate, not committed, per checkout family. Alternative: weight by the person's cost of a late failure. Rejected: no measurement of it exists.

D2. One pack. Today each lane directory is packed into its table's partition count. The unit is a file, so a file longer than `total / workers` fixes the makespan. The run packs all its selected files longest-first into `N` bins, `N` the host's test slots after the budget of D3, and splits a file whose recorded time exceeds `total / N` by test name using the recorded per-test times (`store.ex:121-133`) when the module has no shared `setup_all`. Unrecorded files take the median. Alternative: dynamic work stealing from a shared queue. Kept as a follow-up: it needs a coordinator process per run and the packed order is enough while times are recorded.

D3. Admission by budget. A job declares a vector `{bytes, cores}` from `Budget.cost(kind)` and its kind's core weight; the host keeps one ledger (a directory of lease files under the checkout family, each leased by a held socket as today so the kernel frees it on death) and admits a job when the sum of admitted vectors plus the new one is at most `capacity - reserve`. Waiters are served in arrival order; a smaller job may pass a waiter that does not fit only when the waiter has waited under 60 s, so a large job is not starved. The three pools (gate slot, heavy seat, lane slot) become views of this ledger, so a loop session, a gate, a heavy run and a lane share it. A measured peak above the declared cost (`Result.peak`) raises the stored cost of that kind for the next admission.

D4. Landing queue batches. The queue takes up to `k` ready heads in order, merges them into a throwaway worktree on the base, runs one prepush there and, when green, advances the base to the merge and records each head as landed. On red it bisects: the first half, then the second, down to one head; the culprit goes back to its lane with its findings, the rest land. A head that does not merge cleanly with the others leaves the batch and lands alone. `k` is chosen from the red rate `p` of the last 50 `handback` verdicts (`verdicts.ex:50`): the integer `k` in `1..8` that maximises `k / (1 + E[extra runs])`, where `E[extra runs]` is the expected runs of the bisect under `p` (about `k * p * log2(k)` for small `p`). With `p = 0` it is 8, with a red rate over 0.3 it is 1 and the queue behaves as today. The existing compare-and-swap (`land.ex:6-9`) still moves the base.

D5. Precommit by reach. The tests precommit runs are those that `mix test --stale` selects (the compiler manifest's compile-time and runtime dependencies) unioned with `Closure.affected_in/3` (`closure.ex:222`, files, globs and routes the compiler cannot see). A test tagged `closure: :tree` has the whole tree as its closure and so never runs in precommit. The full suite is the queue's prepush and the host's full run. Alternative: a faster full suite. Not a scheduling matter.

D6. Platform tests once per platform commit. A product gate step qualifies to move when (a) it asserts behaviour that belongs to the platform, (b) its result depends only on the platform commit the product pins, and (c) a platform test can state the same assertion. The platform runs it in its own gates and writes a row `{platform_commit, test, status}` in its verdict record; a product's thin check reads the row for its pin (`mix.exs:141` in RESHER) and fails when the row is missing or red, and runs one smoke assertion of the contract (the hook protocol version and entry points exist). RESHER steps that qualify, read from the aliases only (`/Users/maxsvargal/Documents/Projects/resher-wt/land-1112c/mix.exs`):

| Step | Aliases | Verdict |
|---|---|---|
| `cmd bash test/hooks/hooks_test.sh` | `:228`, `:252` | Qualifies if it asserts the platform hook protocol; task 6.1 confirms by reading the script's assertions |
| `cmd bash test/hooks/approve_flow_test.sh` | `:229`, `:253` | Qualifies: the approval flow is platform behaviour; task 6.1 confirms |
| `cmd bash test/hooks/write_gaps_test.sh` | `:230`, `:254` | Qualifies if it asserts the platform's write guards; task 6.1 confirms |
| `cmd bash test/skill_budget_test.sh` | `:231`, `:255` | Stays unless task 6.1 finds it checks a platform skill |
| `resher.platform.facades`, `resher.ceilings`, `resher.cleanroom.check`, `resher.lint.*`, `resher.contract.verify`, `deps.audit`, `deps.unlock`, `sobelow`, `mutants.check`, `resher.coverage` | product rules over product code and its own lock | Stay |

The script bodies were not read: the repository is outside this change's read scope, so each "if" above is a question for task 6.1, not a finding. Each hook test appears twice (precommit and prepush); the thin check replaces both.

## Risks

D1 can starve a low-`p/t` step that only fails once in a long while: the order never skips a step, only delays it behind others in the same wait, and the gate runs every step anyway. D3 needs a cost for every kind; a kind with no baseline takes the existing fallback (`budget.ex:162`). D4 hides a pairwise interaction between two heads as a red the bisect then attributes to the later one; the bisect's last step runs that head against the base alone, so the finding names the right lane. D5 can pass a commit whose test the graph missed; the queue's prepush catches it before the base moves. D6 leaves a product exposed to a platform fault between pin bumps if the row is stale; the row is keyed by commit so a stale row cannot be read for a new pin.

## Measurements

Each requirement has a measurement task that records `MEASURED <date>` in `docs/measurements/2026.md`, with the host and its load. None is taken here.
