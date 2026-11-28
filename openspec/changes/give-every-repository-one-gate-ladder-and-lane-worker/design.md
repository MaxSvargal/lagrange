## Context

`gatehouse.run` runs a named gate from the step list of `Ops.Gates` (or
a product's preset, `testing/FR-1032`); Lagrange and Axonn call it for
`precommit` and `prepush`. `docs/agents/gates.md` names tiers T0 to T4
and nightly and weekly rows, but only two of them are commands.
The record of `testing/FR-1033` keys a gate's verdict by the tree hash, so
`prepush` can skip the suite on a tree that already passed. The keyless full
run of `gates/FR-010` (`block-the-next-landing-on-a-red-full-run`) is the one
backstop for a key that missed an input; `nightly` reads its note.

The skills install (`coding-loop/FR-128` to `FR-131`) copies skills and
records what it wrote; the lane protocol skill (`coding-loop/FR-147`)
holds the rules every lane shares. Neither knows a product's trailer,
never-open paths or read-only list, which is why an orchestrator's brief
restates them.

## Goals / Non-Goals

Goals: one rung vocabulary; a stated scope per rung; a wall-time budget
per rung that only falls; a check a product can run to see how it
differs; a generated lane-worker definition so a brief is only the task.

Non-goals beyond the proposal: changing any step; running the nightly
host; a per-step time budget (a rung budget names its slowest steps,
which is what a person acts on).

## Decisions

### D1 - A rung is an alias plus an assignment, not a new runner

`gatehouse.run <rung>` already reads a step list per gate name; the
ladder adds `land` and `nightly` as gate names and a `rungs:` list on
each step. Alternative rejected: a separate `mix gatehouse.ladder run`,
which would leave two ways to start the same steps.

### D2 - `land` is the full run the lander already does

The lander's full run on the merged tree (`coding-loop/FR-032` and the
landing queue) becomes `gatehouse.run land`, so a person runs the same
command to reproduce a refusal, and its verdict feeds the `prepush` fast
path of `testing/FR-1033` unchanged.

### D3 - Wall time is one ledger row per run

The ledger records per-step seconds, and steps overlap
(`testing/FR-072`), so a sum overstates the run. One `total` row per run,
written by `Gatehouse.Catches` when the run ends, gives the wall time
with no new file; budgets read the last 20 passing `total` rows.

### D4 - Budgets are ratchet rows with headroom from the p90

The p90 of 20 passing runs absorbs load noise on a shared machine
(`testing/FR-901`), so a budget set from it does not warn on a normal
run; `--write` only lowers, and a raise goes through the deciding-change
rule of `verification/FR-1093`. Over budget warns, never fails, like any
overflow under `testing/FR-059`.

### D5 - The lane worker is rendered from settings, by the skills install

An EEx template in the plugin, rendered with values read from
`.gatehouse.exs`, keeps one source per fact: the trailer lives once in
settings, the rule text once in the template. The skills install already
records written files and refuses to overwrite hand edits, so the agent
file is one more entry in `.gatehouse/skills.json`. Alternative rejected:
a static agent file per product, which drifts from settings the first
time a trailer changes.

### D6 - The brief check reads markers, not prose

The template's sections carry fixed markers (`--no-verify`, `git stash`,
`-C`, the trailer key, the never-open and read-only headings, the text
rule). A test that searches the lane reference's brief field list for
them fails a reference that tells an orchestrator to repeat one, without
judging prose.

### D7 - A rung is a declaration the engine reads (amendment 2026-11-18)

Grounding, on `server/main` 56e74905a:

- `packages/gatehouse/lib/gatehouse/gates.ex:754-765` appends `dead_paths`
  only `if gate in [:precommit, :prepush]`.
- `:800-812` holds the heavy run only `if gate == :prepush`; `:911-926`
  (`run_gate(:prepush)`) refreshes the mirror and the base.
- `:948` and `:995-997` check and record the tree pass only for
  `:precommit`; `:1001` prints the pass only for `:prepush`; `:1483`
  writes step logs only for `"prepush"`.
- `ops/lib/gates.ex:121-124` sets `LAGRANGE_PREPUSH=1` in `wrap(:prepush)`;
  `ops/lib/canary.ex:30` has to unset it for the products.
- `packages/gatehouse/priv/mix/gate_slot.exs:57-70` offloads only when the
  alias text is exactly `gatehouse.run precommit` with no more commands.

Decision: `rungs:` is a keyword list in `.gatehouse.exs`, validated by the
section schema of `declare-gatehouse-settings-in-one-schema`. Each rung
has `scope`, `seat`, `record`, `cheap_first`, `refresh_base`, `offload`,
`push` and `steps`; a rung the product does not name takes the preset's
declaration, and a product overrides one key at a time. The preset holds:

```elixir
rungs: [
  precommit: [scope: :diff, seat: :light, record: :tree, offload: true,
               push: :branch, steps: [:dead_paths]],
  prepush:   [scope: :affected, seat: :heavy, record: :tree, cheap_first: true,
               refresh_base: true, push: :trunk, steps: [:dead_paths]],
  land:      [scope: :tree, seat: :heavy, record: :tree],
  nightly:   [scope: :tree, seat: :heavy, record: :none]
]
```

`Gatehouse.Gates.main/2` resolves the rung once into a `%Gatehouse.Rung{}`
and passes it in the run context; each former branch reads one field
(`dead_paths` comes from `steps`, the hold from `seat`, the base refresh
from `refresh_base`, the tree pass from `record`, step logs from `seat:
:heavy`). A step that needs its rung reads `context.rung.name`; the env
variable and its unset in the canary go. Alternative rejected: keep the
names and add `land` and `nightly` branches, which is the drift F4 found.

Enforcement: `test/gatehouse/gates_rung_test.exs` (S1 to S4) plus a
source test that fails on any `gate ==` or `gate in` match in
`lib/gatehouse/gates.ex`; the settings schema rejects an unknown key.

### D8 - The push hook asks the rungs, and `gates/FR-047` reads them

Grounding: `priv/githooks/pre-push:13` hard-codes
`refs/heads/main | refs/heads/master`; `:35-36` runs `mix openspec.check`,
which a RESHER alias defines as `openspec validate --all --strict`.

Decision: the hook file belongs to `install-git-hooks-from-gatehouse-only`;
this change owns which rung each push needs. The resolved settings that
hook reads carry `githooks.push.trunk_gate` and `githooks.push.branch_task`
derived from the `push:` rungs (`prepush` and `gatehouse.run precommit` by
default), so a product changes them by moving `push:` and never by naming
a task. On a branch push the `:diff` scope is the pushed head against the
merge base with the trunk; a tree whose `precommit` pass is recorded runs
no step. Alternative rejected: a fifth `push` rung, which breaks the four
names of `gates/FR-014` for a check list `precommit` already runs.

Enforcement: `test/gatehouse/githooks_pre_push_rung_test.exs` (S1 to S3)
drives the installed hook in a fixture repository; `mix gatehouse.ladder
--check` holds S4 and the hand-set value check.

### D9 - The rung table is rendered, not written

Grounding: `docs/agents/gates.md:3` says the steps are the `mix.exs`
aliases; its tier table (`:5-15`) lists T1 to T3 and nightly and weekly
rows with no command. `mix gatehouse.table` already renders the step table
to `_build/docs/` and no doc commits it.

Decision: `Gatehouse.Table` gains a rung section rendered from the
declarations; the committed doc keeps the why and points at
`mix gatehouse.brief --gates`. `Gatehouse.Ladder.Check` reads each
Markdown file under `docs:` for a table cell or heading that names a tier
token (`T` plus a digit) or a rung word outside the declared names.
Alternative rejected: a generated block committed into the doc, which
needs a drift check and a merge rule for one table.

Enforcement: `test/gatehouse/ladder_docs_test.exs` (S1 to S3); the check
runs in `prepush` and the canary, as `gates/FR-009` does.

### D10 - Archives are preflight inputs

Grounding: `.gitlab-ci.yml:22` runs `mix archive.install hex phx_new
--force` inside the `prepush` job; `Gatehouse.Preflight.checks/2` covers
deps, npm, the browser, the database, disk and `mise.toml` pins and no
archive.

Decision: a `Gatehouse.Preflight.Archives` check reads `Mix.Local.path_for(:archive)`
and each archive's version, under the same 2-second budget as the other
checks; its gap fix is the install command with the declared requirement.
The CI script line goes; CI runs `mix prepush`, whose preflight names the
gap. Alternative rejected: pin the archive in `mise.toml`, which mise does
not install.

Enforcement: `test/gatehouse/preflight/archives_test.exs` (S1, S2);
`mix gatehouse.ladder --check` holds S3 over `.gitlab-ci.yml` and
`.github/workflows/*.yml`.

## Reuse

- `gatehouse.run` and `Ops.Gates`: run the new rungs; steps gain `rungs:`.
- `Gatehouse.Preset` (`testing/FR-1032`): carries the default assignment.
- `Gatehouse.Catches`: writes the `total` row; its columns are unchanged.
- `testing/FR-1033`: the recorded verdict the `land` rung writes and
  `prepush` reads.
- `gates/FR-010`: the keyless full run `nightly` takes as its suite.
- The canary step: runs `mix gatehouse.ladder --check` in each product.
- `Gatehouse.OpenSpec.SkillsInstall` (`coding-loop/FR-128` to `FR-130`):
  renders and records the agent file, and reports drift and hand edits.
- `lagrange-lane-protocol` (`coding-loop/FR-147`): the rules the agent
  file points to rather than copies.
- Amendment: `Gatehouse.Config` and the settings schema of
  `declare-gatehouse-settings-in-one-schema` validate `rungs:` and
  `preflight: [archives:]`; `Gatehouse.Preset` carries the four
  declarations; `Gatehouse.Table` renders the rung rows;
  `Gatehouse.Preflight` takes the archive check beside `Preflight.Mise`;
  `Gatehouse.Githooks` (owned by `install-git-hooks-from-gatehouse-only`)
  reads the derived push values. Checked and not reused: `Gatehouse.Steps`
  (a step list, not rung properties) and `gate_slot.exs` (its offload test
  of the alias text goes with `admit-every-gate-run-through-one-seat`).

## Enforcement

`mix gatehouse.ladder --check` runs in Lagrange's `prepush` and in each
product's canary. The `total` row is written by every run. The plugin
test checks the template's limits and the lane reference's brief list.

Amendment: `gates/FR-052` by `gates_rung_test.exs` and a source test
with no `gate ==` in `Gatehouse.Gates`; `gates/FR-053` by the installed
hook in `githooks_pre_push_rung_test.exs` and `--check`; `gates/FR-054`
and `gates/FR-055` S3 by `mix gatehouse.ladder --check` in `prepush` and
the canary; `gates/FR-055` S1 and S2 by the preflight before every gate.

## Risks / Trade-offs

- [`land` runs longer than a lane waits] -> it runs in the landing queue,
  not in a lane; a lane's `prepush` stays affected-scoped.
- [A rung budget hides one slow step behind fast ones] -> the warning
  names the three slowest steps, and each step's seconds stay in the
  ledger.
- [A product sets no `never_open:`] -> its section is left out; a product
  with a clean-room rule sets it once.

## Migration Plan

1. Add the `total` row and `mix gatehouse.ladder` (print only).
2. Add `land` and `nightly` aliases and assignments to Lagrange; make the
   lander call `gatehouse.run land`.
3. Seed `ops/baselines/ladder.tsv` from 20 runs of each rung; turn on the
   over-budget warning and `--check` in `prepush`.
4. Ship the template and the install's render; rewrite `references/lanes.md`.
5. Products adopt through the preset; the canary reports until they do.

## Open Questions

None that change the specs; the proposal's Q1 to Q5 carry recommended
answers.
