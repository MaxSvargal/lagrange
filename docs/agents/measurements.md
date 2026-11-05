# Measurements

The runs and incidents behind the rules in the other pages, kept apart so a
reader who wants the rule reads the rule first. Each names the section it backs.

A product's own suite figures live in that product's copy of this page.

## From [`testing.md`](testing.md)

### A shared `_build` ("Pick the run, not the suite")

MEASURED 2026-09-17: another checkout's recompile rewrote all 514 of an application's beams in the middle of a run, which failed 5 tests with `{:error, :beam_lib, {:file_error, ..., :enoent}}`; the same run on a cloned `_build` was green.

### A test that did not earn `:soak` ("Tiers")

⚠️ The worked example is a test that did NOT earn it. MEASURED 2026-09-11, `Lagrange.Storage.Workspace.RepositoryGrowthTest` was 68.7s of a 360.5s suite run — 19% of it in one test — priming a thousand checkpoint commits against a total disk bound, and tagging it looked obvious because its own docstring refused to measure 250 and report on 1000. Measuring what git actually did was what settled it: four loose objects and 16.23 KiB per checkpoint, dead linear, and zero packs at any sample, because a thousand checkpoints write 4000 loose objects against `gc.auto`'s default threshold of 6700. The total was the per-commit rate times the count. The module now reads that rate twice — an early window and a late one with a gap between — which asserts what the total only stood for (a checkpoint cost growing with its history) and costs 10.3s.

### Wall-clock bounds under load ("Tiers", `:benchmark`)

MEASURED 2026-11-05, load average about 50 on 14 cores: gatehouse's looping-link walk took 1.7 s against a 1 s bound, and the engine's quiet-tenant claim 552 ms against a 500 ms bound with an 18.7 ms idle baseline (seed 868876), both with nothing wrong. Both bounds moved to the `:benchmark` tier; the same claim measured 18.9 ms idle and 34.7 ms under the other tenant's load when run alone.

### Preloading a suite's modules (`LagrangeTestKit.start/1`)

MEASURED 2026-11-05: loading every module of the engine suite's loaded applications, 7894 modules, took 5 s at load average 55. Without it, tests that first called a module waited on the code server past the 60 s timeout (the kernel's 14 timeouts in one baseline run, the engine's `AtRunEndTest`).

### Walking every lib file under every namespace (`platform/FR-067`)

MEASURED 2026-11-05, load average about 60 on 14 cores: `package_names_its_dependencies_test.exs` walked 1,829 lib files under 28 top namespaces. With one parse per namespace its S1 test took 104.6 s and S2 71.1 s, both past the 60 s timeout in a full run; with one parse per file, 15.6 s and 5.7 s. A cached walk still read and hashed the file once per namespace: 1.5 s per 100 files.

### The archive index property (`verification/FR-075`)

MEASURED 2026-11-05: 30 runs wrote three fixture files per archived change, 1.7 s of writes against 0.25 s of rendering at load average about 60. The property took 5.7 s inside the `gatehouse_openspec` suite and 2.7 s alone; writing only the delta spec it checks, 0.9 s alone. 9,000 runs of each obligation-lock property, 6,000 of the archive property and twelve whole-suite runs found no failing seed.

### Repeating the engine and kernel suites (`testing/FR-1025`)

MEASURED 2026-11-05 on 14 cores, each run a separate `mix test --warnings-as-errors` from the package directory with the shared `deps`, so each drew its own seed. With the fixes in, the engine and kernel suites passed 20 runs each and failed none. Seven ran before merging `main`, at load average 25 to 47: engine seeds 466629, 385483, 647381, 244884, 420693, 813402, 843318; kernel 964256, 982381, 31344, 588544, 242049, 510080, 629225. Thirteen ran after it, at load average 8 to 25: engine 896787, 550629, 385319, 675852, 552958, 217252, 912399, 223636, 379390, 933563, 358703, 391207, 536517; kernel 385781, 143997, 224941, 612882, 38322, 467647, 754692, 844111, 761450, 613308, 991747, 40367, 934818. A run took 43 to 195 s.

### The browser the driver asked for ("Tiers")

MEASURED 2026-09-15, during `move-onto-elixir-1-20`: bumping the npm pin to `playwright 1.63.0` moved the required Chromium to revision `1243` while this machine's registry held `1228` and `1234`. The driver-only probe passed, the browser suite ran, and what the operator was shown was a browser test failing a product assertion about canvas pan and zoom — a day spent on a viewport that was fine all along, because the only honest diagnosis, `Executable doesn't exist at .../chromium_headless_shell-1243/...`, was two layers below the failure being reported. Note the spelling: `browsers.json` says `chromium-headless-shell` and the registry directory is `chromium_headless_shell-1243`, and headless Chromium is a different download from headed Chromium, not a flag on it.

### The `:real_schemas` sweep ("`async:` and the sandbox")

MEASURED 2026-09-03: 107 modules carried the tag; 85 contained no `Task`, `spawn` or `Sandbox.allow` anywhere in the file. 104 were removed. A `:real_schemas` test costs the test, not the harness; the harness is not worth optimising. MEASURED at the same time: provisioning a tenant is 18ms, `CREATE SCHEMA` 1ms, the whole per-test sweep 20ms -- 10.4s across 509 sweeps, 9% of the run. `synchronous_commit = off` changed nothing (118.8s to 119.8s); pooling tenant schemas would recover about 9s of 116s.

### Leaked containers and volumes ("Clean up what escapes the transaction")

MEASURED: four sandbox containers up 18-19 hours, and 177 dangling Postgres volumes at 11.40 GB, because `container_delete/2` is `docker rm`, not `docker rm -v`.

### Why the no-behavior marker is an opt-out ("What makes a test evidence")

Three alternatives were rejected:

- *Infer it from the diff.* The mutants check reads `tasks.md` and nothing
  else — no git, no compilation — because a gate on the critical path that
  shells out to git is a gate that behaves differently in a worktree, in CI and
  in a fresh clone. A diff also answers the wrong question: touching `lib/` is
  not the same as changing behavior, and a config edit can change plenty.
- *A flag on the `## N.` section heading.* Cheaper to write and too coarse to be
  true: a section that mixes a doc task with an implementation task gets the
  wrong answer for half of it. It is also invisible at the line where the tick
  happens, which is the moment the author is deciding.
- *A separate file listing the behavior-changing task ids.* A second source of
  truth for something `tasks.md` already states, and it drifts the first time
  someone renumbers.

⚠️ Note the direction inverts what task 2.3 of `prove-the-suite-catches-faults`
literally asked to verify — that clause was drafted assuming an opt-in marker,
which its own instruction ("a marker an author cannot forget silently") rules
out. The instruction won.

## From the engine (`agents/FR-469`)

### Per-step overhead

MEASURED 2026-10-16 with `packages/lagrange_engine/test/bench/flow_overhead.exs` (from `packages/lagrange_engine`: `mix test test/bench/flow_overhead.exs`), 200 runs per case, medians divided by five steps. Inserts and jobs count the admission too (thread, run row).

| Case | Engine | ms per step | Inserts per step | Oban jobs per step |
| --- | --- | --- | --- | --- |
| Tool pipeline, five stages | before flows | 97-103 | 10.8 | 1.0 |
| Tool pipeline, five stages | flows | 45.65 | 10.8 | 1.0 |
| Flow, five plain steps | flows | 12.09 | 2.6 | 1.0 |
| Flow, five pure steps | flows | 13.28 | 1.0 | 0.2 |
| 1,000 waiting runs, one check each | flows | 17.64 per check | 1.0 per check | 1.0 per check |

The four flows rows were taken back to back in one run on 2026-10-16. Pure steps cut inserts by 2.6x and jobs by 5x, but not wall time: 13.28 ms against 12.09 ms per step, so `PureFive` is not faster per step on this machine. A wait costs one job and one insert per check, where one sweep job would check every row.

⚠️ Wall time is load-bound. Four runs gave 77.81, 102.68, 96.96 and 179.27 ms per step while other agents ran suites on the same machine; only the middle two agree within 20%. The inserts and the jobs were identical in all four runs, so they are the comparable numbers; compare wall time only between runs taken back to back.

## From the commit gate (`testing/FR-1033`)

### What stays in front of a commit

MEASURED 2026-11-05 in the lane worktree of `hand-back-a-lane-after-a-trial-merge`, load average 46 to 55 from parallel lanes on the same machine.

| What runs before the commit | Wall time |
| --- | --- |
| `mix precommit` before the change (the step times of one run, summed) | 222 s |
| `mix gatehouse.step readonly` as the hook runs it | 33.8 s, 37.3 s |
| the same with `MIX_ENV=test` already set (no gate-env re-run) | 16.2 s |
| `mix gatehouse.step test_integrity` as the hook runs it | 30.3 s |

Each guard's own work is under 1 s (`readonly` took 0.1 s inside the gate); the rest is booting `mix` twice per step under that load. The background job runs the rest of the gate after the commit.

The proposal's metric, foreground gate time per lane-hour (9.68 of 30.35 lane-hours before), needs the next wave's transcripts and the same scripts; it is not measured yet.

## From the change brief (`testing/FR-1036`)

MEASURED 2026-11-05 in the lane worktree of `hand-back-a-lane-after-a-trial-merge`: the bytes `mix gatehouse.brief --change <id>` prints, against the proposal's target of under 40 KB read before the first edit (75 to 100 KB before).

| Change | Contexts named | Bytes |
| --- | --- | --- |
| `hand-back-a-lane-after-a-trial-merge` | `Gatehouse`, `Handback` | 4511 |
| `grade-what-an-agent-changed` | `Gatehouse`, `Readonly`, `SourceRules` | 7954 |
| `catch-on-commit-what-the-push-catches` | none under the declared tree | 478 |

Lagrange's `.gatehouse.exs` declares no `brief:` section, so `mix gatehouse.brief --change` there stops naming the missing section. The figures come from `Gatehouse.Brief.Change.text/2` with a throwaway declaration: one `:l2` context per top-level module of `packages/gatehouse/lib/gatehouse`, the namespace `Gatehouse` as `:l3`. The precommit step list is most of each context's bytes.
