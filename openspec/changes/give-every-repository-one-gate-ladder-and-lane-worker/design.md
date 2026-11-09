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

## Enforcement

`mix gatehouse.ladder --check` runs in Lagrange's `prepush` and in each
product's canary. The `total` row is written by every run. The plugin
test checks the template's limits and the lane reference's brief list.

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
