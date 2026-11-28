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
  of `testing/FR-1033`, `land` the full suite once per landing entry and
  records its verdict, `nightly` the canary and mutation, with the
  keyless full run of `gates/FR-010` as its suite.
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

## Amendment 2026-11-18 (rules and gates review)

The gates review (F4, the push side of F12, F17) found that the rungs
have names but no declared properties, so the engine carries their
behaviour as name branches: `dead_paths` is appended only when
`gate in [:precommit, :prepush]` (`packages/gatehouse/lib/gatehouse/gates.ex:780`),
the heavy hold and base refresh run only `if gate == :prepush` (`:803`),
the tree verdict is checked and recorded only `if gate == :precommit`
(`:948`, `:995`), step logs are written only `if gate == "prepush"`
(`:1483`), Lagrange's `wrap/2` sets `LAGRANGE_PREPUSH=1` for its steps
(`ops/lib/gates.ex:148`), and the slot alias offloads only when its text
is exactly `gatehouse.run precommit` (`priv/mix/gate_slot.exs:57-70`).
A rung named anything else, or started as `mix gatehouse.run precommit
--base X`, gets none of it. The push hook hard-codes `main | master`
(`priv/githooks/pre-push:13`) and runs `mix openspec.check` on a branch
push (`:35-36`), a name a product alias shadows. `docs/agents/gates.md:3-15`
says the steps are the `mix.exs` aliases and lists tiers T1 to T3 that
no command runs, and CI installs `phx_new` in the job script
(`.gitlab-ci.yml:22`), outside the preflight.

Added:

- **Rungs declare their properties (`gates/FR-052`).** `rungs:` gives
  each rung `scope:`, `seat:`, `record:`, `cheap_first:`,
  `refresh_base:`, `offload:`, `push:` and its implicit `steps:`; the
  preset declares the four. The engine reads the properties and never a
  rung's name; a step reads its rung from the run context.
- **The push hook runs declared rungs (`gates/FR-053`).** A trunk push
  (the trunk from the resolved `base:`) needs the recorded pass of the
  `push: :trunk` rung; a branch push runs the `push: :branch` rung. The
  two push values of `gates/FR-047` are derived from these rungs.
- **The rung table is generated (`gates/FR-054`).** `mix gatehouse.table`
  renders the rungs from their declarations; no committed doc holds a
  hand-written tier table, and `mix gatehouse.ladder --check` reports a
  doc naming a tier no rung declares.
- **Archive prerequisites sit in the preflight (`gates/FR-055`).**
  `preflight: [archives:]` names each Mix archive a gate needs; a missing
  one is a preflight gap naming its install command, and CI installs
  nothing the preflight does not list.
- **`gates/FR-009`'s hook clause follows `gates/FR-053`:** the
  conformance check reports a `pre-push` hook that does not run the
  declared push rungs, not one that skips `mix openspec.check`.

Deleted: every `gate ==` and `gate in` branch in `Gatehouse.Gates`, the
`LAGRANGE_PREPUSH` variable and its `wrap/2` setter, the hook's
`main | master` pattern and its `mix openspec.check` call, the hand
tier table in `docs/agents/gates.md`, and the `phx_new` line in
`.gitlab-ci.yml`.

New dependencies: `rebuild-the-gates-on-one-check-kernel` (a rung's
implicit steps are kernel checks with derived commands) and
`install-git-hooks-from-gatehouse-only` (it owns the hook files and the
`githooks.push` keys this amendment derives). The settings schema of
`declare-gatehouse-settings-in-one-schema` validates `rungs:` and
`preflight: [archives:]`; it comes through the kernel's dependency.
Admission and the queue behind `seat:` and `offload:` belong to
`admit-every-gate-run-through-one-seat`; this change only declares them.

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
  (approved, holding `gates/FR-001`); `gates/FR-010` is
  `block-the-next-landing-on-a-red-full-run`'s, named in `depends_on`.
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
  to `gates/FR-009` and `gates/FR-014`, and `gates/FR-052` to `gates/FR-055` (amendment).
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
