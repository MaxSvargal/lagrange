## Why

`spend-the-prepush-on-what-changed` (approved) narrows the prepush tests to what changed, but three package-wide steps (`packages/gatehouse/lib/gatehouse/steps.ex:213`) still run for every package on every prepush: `boundary.packages`, `packages_compile_alone` and `sobelow`. They are the longest steps of the Lagrange prepush. This change amends that change; it does not edit it.

## Evidence

All MEASURED 2026-11-21 from `~/.claude/orchestrator/research-checks-speed-1121.md` (dev1 `.git/gatehouse/events.jsonl` and prepush logs, 2026-11-14 to 2026-11-21):

- Prepush step medians on dev1: `boundary.packages` 3703 s, `sobelow` 3011 s, `packages_compile_alone` 1492 s, `test.affected` 1055 s.
- dev1 prepush runs 2026-11-18 to 2026-11-21: 46 runs, 8 green (median 2355 s), 36 red (median 3072 s, 34.2 h), 2 exit 130. Over 8 days: 32 failed (median 5351 s, 44.2 h), 6 passed.
- Heavy seat waits: 81, median 2155 s, 43.8 h.

Estimate (not measured): up to 0.6 of the 8200 s step time saved per prepush, about 410 seat minutes a day at 5 prepushes a day.

## What Changes

- Each package's result of the three steps is keyed by its closure hash (the package and the packages it depends on), and a prepush runs the steps only for packages whose closure changed (`gates/FR-074`).
- A full run of the three steps happens once a day on main, so a key defect is found within a day (`gates/FR-075`).
- A `sobelow` run that fails because it needs the network or a writable home is recorded as an environment red, not a finding (`gates/FR-076`).

## Non-Goals

- Changing what the three steps check.
- Changing the affected-test selection of `spend-the-prepush-on-what-changed`.

## Impact

`packages/gatehouse` (prepush plan, step keys), the three step definitions.

## Consumers

- Lagrange's own prepush, on a diff that touches one package: the three steps run for that package and its dependents (`packages/gatehouse/lib/gatehouse/steps.ex`).
  Cost: a stale closure key could skip a package that changed; the daily full run on main guards it.
  Escape hatch: `--full` runs every package.
- A product with several packages, such as RESHER's prepush on a one-package lane (`packages/gatehouse/lib/gatehouse/planner.ex`): the plan lists only that package's closure.
  Cost: the same.
  Escape hatch: the same.
