# Measurements

The runs and incidents behind the rules in the other pages, kept apart so a
reader who wants the rule reads the rule first. Each names the section it
backs; the full records are in
[`docs/measurements/2026.md`](../measurements/2026.md) under the same
headings, or in the change a pointer names.

A product's own suite figures live in that product's copy of this page.

## From [`testing.md`](testing.md)

### A shared `_build` ("Pick the run, not the suite")

MEASURED 2026-09-17: another checkout's recompile rewrote all 514 of an application's beams in the middle of a run, which failed 5 tests with `{:error, :beam_lib, {:file_error, ..., :enoent}}`; the same run on a cloned `_build` was green.

### A test that did not earn `:soak` ("Tiers")

MEASURED 2026-09-11: `Lagrange.Storage.Workspace.RepositoryGrowthTest` spent 68.7s of a 360.5s run priming a thousand checkpoints. Git wrote a constant 16.23 KiB per checkpoint, so the module reads that rate in two windows, 10.3s, instead of earning `:soak`. Full record: `2026.md`.

### Package suites under load ("Tiers", `:benchmark`; `testing/FR-1025`)

MEASURED 2026-11-05 on 14 cores at load average 8 to 60: two wall-clock bounds missed with nothing wrong and moved to `:benchmark`; preloading the engine suite's 7894 modules took 5 s and ended code-server timeouts; one parse per file cut the `platform/FR-067` walk from 104.6 s to 15.6 s; the `verification/FR-075` archive property fell from 2.7 s to 0.9 s alone; the engine and kernel suites passed 20 seeded runs each. Records and seeds: `openspec/changes/keep-the-package-suites-honest/design.md`, "Measurements".

### Gate steps and the Rust question (`testing/FR-1055`)

MEASURED 2026-11-05, load average 7 to 10 on 14 cores: `mix precommit --all` took 114.5 s (median of 3), 107.3 s of it `boundary.packages`; at load 17 to 30, `git` processes took 15.1 of `source_rules`' 23.9 s. No heavy step is CPU-bound in Lagrange's code past a content cache, so none pays to rewrite in Rust. Tables: `openspec/changes/scan-the-repository-once-per-gate-run/design.md`.

### The browser the driver asked for ("Tiers")

MEASURED 2026-09-15: a `playwright 1.63.0` pin wanted Chromium revision `1243` while the registry held `1228` and `1234`, and the suite failed a product assertion instead of naming the missing executable. The registry directory is `chromium_headless_shell-1243` (`browsers.json` says `chromium-headless-shell`), a different download from headed Chromium. Full record: `2026.md`.

### The `:real_schemas` sweep ("`async:` and the sandbox")

MEASURED 2026-09-03: 104 of 107 tagged modules lost the tag; the per-test sweep is 20ms, 10.4s across 509 sweeps, 9% of the run. Full record: `2026.md`.

### Leaked containers and volumes ("Clean up what escapes the transaction")

MEASURED: four sandbox containers up 18-19 hours, and 177 dangling Postgres volumes at 11.40 GB, because `container_delete/2` is `docker rm`, not `docker rm -v`.

## From the engine (`agents/FR-469`)

### Per-step overhead

MEASURED 2026-10-16 with `packages/lagrange_engine/test/bench/flow_overhead.exs`: flows cut a five-stage tool pipeline from 97-103 to 45.65 ms per step; pure steps cut inserts 2.6x and jobs 5x, not wall time. Wall time is load-bound: compare it only between back-to-back runs. Table: `2026.md`.

## From the coding loop design (`run-a-change-through-a-coding-loop`)

### Fresh-session ramp-up ("why batch tasks")

MEASURED 2026-11-06 over the 40 lane transcripts of 2026-11-05 that made an edit, counted up to each session's first edit tool call: a median of 11.0 minutes (quartiles 6.7-14.0), 98K tokens of context growth past the shared 52K prefix (quartiles 75K-115K), and 10.6 KB of rules read through tool calls (quartiles 6.7-17.9 KB). The first tool call comes after a median of 3 seconds. Full record: `2026.md`.

## From the event record (`record-agent-work-in-one-event-shape`)

### The first import

MEASURED 2026-11-06 with `mix gatehouse.events import` on the shared events file of this repository: 69,301 rows imported, 69,296 from the catch ledger, 2 from the friction ledger and 3 from the verdict record. The two friction rows, the `commit-msg` smoke test of 2026-11-05 on `lane/refusals`, are excluded with reason `smoke`. 216 ledger rows that the first gates with events wrote both ways are excluded with reason `live_duplicate`, matched by minute, gate, step and sha. After both, `mix gatehouse.events count` reads 69,139: 69,134 `gate_step`, 2 `gate_run`, 3 `verdict`, 0 `refusal`.

### Which transcripts the session ingest reads

MEASURED 2026-11-06 over the harness transcripts of this machine, 582 sessions and 1,731 subagents: one agent's first `cwd` is a Lagrange worktree, one more is a removed one, and 143 Lagrange lane agents ran with `cwd` in the RESHER orchestrator's worktree, reaching Lagrange by absolute paths. `mix gatehouse.sessions ingest` reads by working directory, so until lane agents start in their worktree the weekly cost is a lower bound.
