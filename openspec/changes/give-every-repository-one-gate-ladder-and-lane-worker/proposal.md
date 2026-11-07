## Why

Three repositories run gates and lanes, and each runs them its own way.

- **The gate names mean different runs.** Lagrange and Axonn alias
  `precommit` and `prepush` to `gatehouse.run`, and their pre-push hooks
  are the same file: `mix prepush` for a push to `main`, `mix
  openspec.check` otherwise. RESHER lists 16 commands under `precommit`
  and 24 under `prepush` by hand, its `prepush` runs the whole suite, the
  browser and storage suites, mutants and coverage, and it has no
  pre-push hook (`mix.exs` and `.githooks/`, read 2026-11-06). No
  repository has a `land` or `nightly` alias; `docs/agents/gates.md`
  describes tiers T0 to T4 and a nightly row that no command runs. An
  agent that moves between products learns three ladders.
- **No rung has a time budget.** The catch ledger records each step's
  seconds, not the run's. Over 2026-10-30 to 2026-11-06 (MEASURED
  2026-11-06, `<common-dir>/gatehouse/ledger.tsv`), 1016 passing
  `precommit` runs summed a median of 52.5 step-seconds (p90 250.3), and
  59 full passing `prepush` runs a median of 1673 (slowest step median
  1164), beside 152 fast-path `prepush` runs at 0. `testing/FR-1029`
  caps the number of steps; nothing caps or ratchets the time a rung
  takes, so a slow step lands unnoticed.
- **Every lane brief repeats the rules.** The orchestrator's lane
  reference (`references/lanes.md`) already says the rules live in
  `lagrange-lane-protocol`, yet the brief this lane received restated
  about 400 bytes of git, text, trailer and read-only rules in its first
  paragraph, because the product-specific parts (the trailer, the paths
  an agent must not open, the read-only list) live in no file a lane
  loads. No repository has `.claude/agents/`.

## What Changes

- **One ladder (`gates/FR-014`).** Every repository has four rungs with
  the same names, `precommit`, `prepush`, `land` and `nightly`, each an
  alias of `gatehouse.run <rung>`; `mix gatehouse.ladder` prints the
  rungs with their trigger, scope, steps and budget.
- **Each rung's scope (`gates/FR-007`).** `precommit` runs on the diff,
  `prepush` on the affected projects with the recorded-verdict fast path
  of `gates/FR-003`, `land` the full suite once per landing entry and
  records its verdict, `nightly` the full suite with the canary, mutation
  and the periodic backstop of `gates/FR-005`.
- **Budgets as ratchets (`gates/FR-008`).** `ops/baselines/ladder.tsv`
  holds each rung's budget in wall seconds with a `MEASURED` line and a
  target. Each run records its wall time in the ledger; a run over
  budget names its three slowest steps; `--write` only lowers a row, and
  a raise names its deciding change (`verification/FR-1093`).
- **A conformance check (`gates/FR-009`).** `mix gatehouse.ladder --check`
  reports a missing rung, an alias that is not `gatehouse.run`, a hook
  that skips its rung, a whole test suite in `precommit` or `prepush`, a
  budget row without `MEASURED`, a `nightly` without a schedule, and a
  stale lane-worker file. The canary runs it in each product as a report.
- **A shipped lane worker (`coding-loop/FR-161`).** The skills install
  writes `.claude/agents/lane-worker.md`, generated from the plugin's
  template and the product's `.gatehouse.exs`: the paths not to open,
  the read-only paths, the text rule, the commit trailers, the rung
  names, the hand-back format and the never-ask rule.
- **Drift is reported (`coding-loop/FR-162`).** The install's `--check`
  and the conformance check report a lane-worker file that no longer
  matches its sources, and never overwrite a hand edit.
- **The brief carries only the task (`coding-loop/FR-163`).** The
  orchestrator starts each lane as the `lane-worker` agent and its brief
  holds only the task fields; a plugin test fails a reference that tells
  the orchestrator to repeat a rule the definition carries.

## Non-Goals

- Moving RESHER's own steps into `gatehouse.run`. The conformance check
  reports what differs; RESHER's adoption is its own change, through the
  preset of `testing/FR-1032`.
- New steps. Each rung runs steps that exist; this change names where
  each runs and how long the rung may take.
- Hosting the nightly run. The schedule is declared; the host that runs
  it is `run-the-loop-the-same-on-every-host`'s.
- A Cursor agent definition. Cursor reads `.claude/skills/`; it has no
  agent file to write yet.

## Metric

- Rungs with the same name and command across the three repositories:
  2 of 4 in Lagrange and Axonn, 0 of 4 in RESHER on 2026-11-06; target
  4 of 4 in each.
- Rungs with a measured time budget: 0 of 4; target 4 of 4.
- Bytes of rules restated in a lane brief: about 400 in this lane's
  brief; target 0, checked by the plugin test.

## Risks and open questions

- **Q1. Should `land` and `nightly` be aliases a person can run, or
  only queue and schedule entries?** Recommended: aliases. A person
  reproducing a refused landing runs `mix land` on the merged tree and
  sees what the lander saw.
- **Q2. Starting budgets and targets.** Recommended: each budget starts
  at the p90 of its rung's last 20 passing wall-time rows once the
  ledger records them, and until then at the targets: `precommit` 180 s,
  `prepush` 600 s with a 60 s fast path, `land` 1800 s, `nightly`
  14400 s. The step-second sums above overstate wall time, since
  `prepush` runs independent steps at once (`testing/FR-072`).
- **Q3. Does an over-budget run fail?** Recommended: no, it warns with
  the three slowest steps, like every overflow under `testing/FR-059`;
  the ratchet is that the row only falls, and a raise names a change.
- **Q4. Should RESHER's prepush lose its whole-suite steps now?**
  Recommended: no. The canary reports the finding; RESHER moves them to
  `land` and `nightly` in its own change, since its suite is its
  regression net until `land` exists.
- **Q5. Where do the product's lane-worker values live?** Recommended:
  in `.gatehouse.exs` keys that already exist (`readonly:`, `text:`) plus
  two new ones, `commits: [trailers:]` and `lane_worker: [never_open:,
  notes:]`, so the definition is generated, never hand-written.
- Risk: the `gates` capability is created by `split-the-testing-capability`
  (approved, holding `gates/FR-001`); `gates/FR-003` to `FR-005` live on
  lanes (`land-every-lane-through-one-queue`, and the canary and Molecule
  drafts in the `agent-throughput` worktree). This change names them in
  prose and adds each to `depends_on` at its trial merge.
- Risk: a generated agent file that a product edits by hand. Mitigation:
  `coding-loop/FR-129` already reports and keeps such a file; the
  product's own text goes in `lane_worker: [notes:]`.
- Risk: a long `.claude/agents/lane-worker.md` costs every lane its
  bytes. Mitigation: the template stays under 60 lines and points at the
  protocol skill for the rules it shares.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates` (created by `split-the-testing-capability`): adds `gates/FR-007`
  to `gates/FR-009` and `gates/FR-014`.
- `coding-loop` (created by `run-a-change-through-a-coding-loop`): adds
  `coding-loop/FR-161` to `coding-loop/FR-163`.

## Impact

- `packages/gatehouse`: `Gatehouse.Ladder` (rungs, budgets, conformance),
  `mix gatehouse.ladder`, a `total` row per run in `Gatehouse.Catches`,
  `gatehouse.run land` and `gatehouse.run nightly`.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.SkillsInstall`
  renders `priv/claude_plugin/agents/lane-worker.md.eex`; the
  orchestrator's `references/lanes.md`.
- Lagrange: `mix.exs` aliases, `ops/baselines/ladder.tsv`,
  `docs/agents/gates.md` (the tiers table becomes the ladder), the
  `.gatehouse.exs` keys of Q5.
- Products: report-only findings through the canary until each adopts.
