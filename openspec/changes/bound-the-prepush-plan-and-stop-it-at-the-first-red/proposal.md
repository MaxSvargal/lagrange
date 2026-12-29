## Why

The server proof `lagrange-prepush` on `dev1` spends most of its time on work that cannot change its verdict. Logs of six Lagrange runs, read on 2026-11-16 (design.md, `## Evidence`), show four causes, and a fifth follows from the code:

- **A red run takes 2-5x longer than a green one.** The `affected` step ran 1180-4586 s in four red runs against 77-278 s in green ones. In each red run the first failing lane ended at 250-553 s. `deployment/FR-257` sets `GATEHOUSE_KEEP_GOING=1` on the server, so the stop rule of `testing/FR-1073` never holds, and the reruns alone of `testing/FR-1006` then add 132-2505 s, one test at a time, after every lane has ended.
- **The plan is over-split.** Run `e0c8f1dd` cut 183 items, 113 of them one file of `lagrange_model_access` and 21 of `ops` rank 3, and predicted 1577538 s, "about 397999 s of wall time on 16 lanes". Its item `ops-r3-1of21` was predicted at 397999 s and ran 410 s. The cause is the directory ratio of `testing/FR-1244` (design.md, D2). About 20 items held no file at all, so each ran the whole `lagrange_model_access` suite (103-173 s).
- **Cores sit idle beside waiting lanes.** The steps recorded 3.8-5.5 cores of CPU over wall on 16 cpus and 242-1699 s of idle cores beside waiting lanes. At 244 s of run `0d8e3e32` one lane ran, one waited, the host's load was about 3 and 7 cores read idle, and nothing was admitted.
- **Two static steps never pass earlier.** `sobelow` (192-795 s) and `packages compile alone` (206-428 s) rerun on every proof. Neither declares the inputs it reads, so the ledger of `verification/FR-069` never skips them. The per-project skips of `testing/FR-1125` and `testing/FR-1289` are approved and not built. Since 2026-11-16 this cause is answered in `spend-the-prepush-on-what-changed`: `testing/FR-1306`, the step's early end, moved there beside the two skips it builds on.
- **A red unit lane does not stop the heavy work beside it.** The stop flag of `testing/FR-1073` lives inside one step, so a container scenario waiting for its heavy-run turn still starts after another step went red, and the failure reaches the run record only when the gate ends. `testing/FR-1123` moved here from `slim-the-docker-tier` on 2026-11-16 to close this.

## What Changes

- **Superseded by `keep-a-prepush-going-and-stream-each-red` (owner, 2026-12-04): the server proof keeps going by default; settings of 0 stop it.** ~~**The server proof stops at its first red.**~~ `deployment/FR-257` is modified: `lagrange_loop_keep_going` defaults to 0, and `lagrange-prepush` starts its unit with `GATEHOUSE_KEEP_GOING=0` unless the run is `--nightly` or is started with `--keep-going`. The new `--keep-going` option survives the heavy-run queue. A run with `GATEHOUSE_KEEP_GOING=0` is allowed by `gates/FR-019` S3 and keeps the stop rule even on a reference run.
- **A red step stops its reruns alone and names what it skipped** (`testing/FR-1302`). Once a test fails alone, no other lane's failures are rerun. The step's summary row gives the counts of items not started and failures not rerun, and the failure report lists them by name.
- **A prediction is bounded by what was recorded** (`testing/FR-1303`). A file's prediction, after any scaling, never exceeds its own slowest recorded time times the configured factor, or the slowest recorded file of its directory when it has no row. The ratio is fitted on each lane's time net of its directory's start cost. A test faster than 1 ms counts as 1 ms, so a file with tests is never predicted at zero.
- **An item is never empty and never tiny** (`testing/FR-1304`). A file above the share gets an item of its own while the rest of its directory is still cut to the share. No item holds no file. No item is below the configured floor (default 4 files or 20 predicted seconds) unless it is the last of its directory.
- **Admission adds lanes while the host is idle** (`testing/FR-1305`). The idle reading is the mean over a window, not one 1-second sample. A lane in its settle window counts its own measured CPU, not a whole core. A lane's memory cost is its recorded peak once one exists.
- **Superseded in part by `keep-a-prepush-going-and-stream-each-red` (owner, 2026-12-04): a gate keeps going by default (`testing/FR-1832`), so this stop holds only under `GATEHOUSE_KEEP_GOING=0`, and each red is reported at once by `testing/FR-1833`.** **A gate's first failure stops its waiting heavy work and is reported at once** (`testing/FR-1123`). Any blocking lane or step that fails sets one run-wide flag. While it is set, `Gatehouse.HeavyRun.turn/2` gives a waiting container scenario no turn, and the scenario is named as not run. The failure line reaches stdout and the run's record within 5 s of its lane ending. `GATEHOUSE_KEEP_GOING=1` keeps everything running, except that with it a red of the prepush cheap stage still starts none (`testing/FR-1308`). Moved here from `slim-the-docker-tier` (task 10.1, now 2.3) on 2026-11-16.

## Non-Goals

- Choosing which tests a change selects. `select-tests-by-the-functions-they-reach` narrows the closure (not landed). This change bounds the plan for whatever set is selected.
- Fixing or classifying the load flakes that more lanes may surface. That is `name-the-load-flakes-and-fix-them-at-their-causes`. Its alone reruns (`testing/FR-1006`) are only limited here once a failure is confirmed.
- A person's local run. It already stops at the first failure (`testing/FR-1073`). A loop run keeps going under `gates/FR-019`. (Superseded by `keep-a-prepush-going-and-stream-each-red`: every run keeps going by default.)
- The static steps. The per-project skips of `testing/FR-1125` and `testing/FR-1289` and the early end of a fully skipped step (`testing/FR-1306`, this change's former task 6.1) live in `spend-the-prepush-on-what-changed` (tasks 2.0, 2.1 and 2.3) since 2026-11-16.
- The start admission of a whole prepush on a loaded host (`deployment/FR-395`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-1123` (a gate's first failure stops its waiting heavy work), `testing/FR-1302` (a red step stops its reruns and names what it skipped), `testing/FR-1303` (bounded predictions), `testing/FR-1304` (item floor, no empty item) and `testing/FR-1305` (admission on a windowed idle reading). `testing/FR-1303` narrows the ratio of `testing/FR-1244`. `testing/FR-1305` replaces the whole-core settle count of `testing/FR-1242`. Both requirements belong to the approved, unarchived `spend-a-gates-wall-time-on-its-idle-cores` (design.md, D6).
- `deployment`: MODIFIED `deployment/FR-257`: the server proof keeps going by default, settings of 0 stop it at its first red, and `--nightly` or `--keep-going` keeps going whatever the settings hold (SCR-002).

## Impact

- `packages/gatehouse`: the lane runner, the cut, the prediction, admission and the budget reader (`lib/gatehouse/tests/lanes.ex`, `affected.ex`, `prediction.ex`, `recorder.ex`, `lib/gatehouse/budget.ex`), the run-wide failed flag and the `:cancelled` answer of `Gatehouse.HeavyRun.turn/2`, and the summary row and failure report.
- `docs/agents/testing-runs.md`: the fail-fast report and `GATEHOUSE_KEEP_GOING`.
- `packages/lagrange_host/priv/ansible/roles/loop_host`: `defaults/main.yml`, `files/lagrange-prepush`, `templates/prepush.env.j2`.
- `docs/agents/measurements.md`: the before and after wall times on `dev1`.
- No product code and no Ash resource. The default flips for the server proof only.
