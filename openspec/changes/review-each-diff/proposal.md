## Why

Gatehouse answers "did the rules pass". A reviewer also asks what this diff can break, whether its tests would notice, and whether it does what its change says. The parts already exist as separate tools: `gatehouse.mutate --base`, `gatehouse.affected`, the reference graph, `api.snapshot` and the change's contract. Nobody reads them together, and nobody measures whether any rule earns its place. In Lagrange's ledger, 18 of the 45 steps with 20 or more runs have never failed, and `package_surface` failed 182 of 733 runs. Neither number says whether a rule helps.

Depends on: `stop-the-gates-reporting-green` for honest outcomes and the remote workflow, and `state-the-public-surface` so that blast radius means the real surface. It lands before `specify-the-core-before-more-tooling` freezes `verification`.

## What Changes

- **One report per diff.** `mix gatehouse.review --base REF` gathers blast radius, surviving mutants, affected tests and scope against the change's contract. Each finding names a file, a line, a claim and how it fails. The report says what ran and what did not.
- **The report comments, and the gates block.** Blocking stays with `mix precommit` and `mix prepush`. The remote workflow posts the report on a pull request as one comment it keeps updated.
- **Each rule's yield is measured.** A finding gone by a later run counts as acted on. A rule that is mostly ignored gets listed for removal.
- **A benchmark from real defects.** Past fixes are reversed to give known bugs, and clean commits give false alarms. Each change to the reviewer can then be measured.
- **An outside judge can add comments.** An LLM reviewer plugs in as a command, after the benchmark exists. It never blocks, and a citation outside the diff is dropped.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: the diff report, mutants within it, rule yield, the benchmark, and judges.

## Impact

- `gatehouse`: new `Gatehouse.Review` and `mix gatehouse.review`, reading `Gatehouse.Mutation`, `Gatehouse.Tests.Lanes`, `Gatehouse.Graph.References`, `Gatehouse.Api`.
- `gatehouse_openspec`: the scope source and `mix openspec.ash.verify`.
- `.github/workflows/`: one report step, on the workflow from `stop-the-gates-reporting-green`.
- Products get the task through their pin and change nothing.

## Non-Goals

- Change coupling and churn hotspots. Measured here, coupling flagged far more than it confirmed, and design D5 holds the numbers.
- Report findings blocking a push. A blocking check belongs in `precommit`, once its yield earns it.
- A judge blocking, editing code or holding secrets.
- Choosing an LLM vendor, or `gatehouse` depending on `lagrange_model_access`.
- Writing new rules from history here. Task 5.2 lists candidates, and each rule lands on its own.

## Consumers

- People and agents opening a Lagrange pull request.
  Cost: one comment per pull request, and CI minutes for mutants.
  Escape hatch: the report never blocks, and its mutant budget is configurable.
- Reelsberry and Axonn.
  Cost: nothing until they run the task or add the workflow step.
  Escape hatch: both are optional.
