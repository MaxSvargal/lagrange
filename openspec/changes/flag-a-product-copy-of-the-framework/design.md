## Context

Axonn at `0b9ecfdd9`, Lagrange at `e0e5e1e19`. `keep-one-copy-of-the-tooling` (approved) holds `testing/FR-927` with a contract and task 2.4, not started.

### Evidence: what `testing/FR-927` alone misses

| Axonn copy | Same path under `ops/`? | Same module? | Content share | Caught by FR-927 |
|---|---|---|---|---|
| `ops/lib/gates/source_rules/core.ex` vs gatehouse's | no | yes | low (different rule sets) | no |
| `ops/lib/package_tests.ex` vs Lagrange's | yes (Lagrange's own `ops`, not shipped) | yes | low | no: Lagrange's `ops/` is not a shipped file |
| `ops/lib/tier_lanes.ex` vs `LagrangeTestKit.Lanes` | no | no | high | no |
| `ops/ansible/molecule/push_deploy` | no | n/a | n/a (calls shipped scripts by path) | no |
| `.claude/hooks/guard-bash.sh` vs pawl's | no | n/a | partial | no |

Content share is the measure that catches a renamed copy; module name catches a diverged one. Path alone catches neither.

## Goals / Non-Goals

**Goals:** a new copy fails the gate the day it is written.

**Non-Goals:** see proposal.

## Decisions

### D1. Three matchers, one step

`Gatehouse.FrameworkCopies` indexes the framework dependency once per lock hash (cached under `_build`): shipped relative paths, `defmodule` names, and per-file sets of normalized lines (trimmed, comments and blank lines dropped, lines under 12 characters dropped). A product file under `roots:` (default `ops`, `lib`, `apps/*/lib`, `.claude/hooks`) is checked against all three. `testing/FR-927` is the path matcher. Rejected: an AST diff, which costs more and misses shell and YAML.

### D2. Share

Share is the product file's normalized lines found in one framework file, divided by its normalized line count. Default 0.8; task 1.1 measures Axonn's files and records the distribution here before the default is fixed.

### D3. Inventory defaults

`LagrangeHost.Inventory` already reads role defaults (`platform`, `loop_host`). It loads every role's `defaults/main.yml`, compares product group and host vars by key and value, and reports equals. `mix host.inventory_defaults --fix` (the fix of the preset step `inventory_defaults`) removes it by deleting the key's line in the YAML file; no writer exists today, so the task adds a line-level remover that keeps comments. A key whose role is not a package role is ignored.

### D4. Enforcement

Each scenario has a test in `proposed/contract.yaml`. The step joins the preset's precommit; `mix host.inventory_defaults` runs the inventory comparison, and the preset step `inventory_defaults` runs that task.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Gatehouse.PackageSurface` (scans packages for product names) | Adopted for walking the dependency's shipped files |
| `Gatehouse.SourceCache` | Adopted for the cached index |
| `LagrangeHost.Inventory` role-default reads | Extended to all roles |
| `keep-one-copy-of-the-tooling` task 2.4 | Carried out by this change's task 2.1 (SCR-002 there); its `testing/FR-927` contract and test path are unchanged |

## Risks / Trade-offs

- [False positives on generated boilerplate] → Lines under 12 characters and `use`/`alias` lines are dropped; task 1.1 measures before fixing the share.
- [Axonn fails the day it takes the pin] → Task 3.1 lands after `move-the-gate-engines-into-gatehouse` and `move-the-suite-ledgers-into-gatehouse`, and any remaining copy gets an `allow:` entry with its change named.

## Migration Plan

1. Measure, then add the step and the inventory comparison.
2. Axonn and Reelsberry: take the pin, run `mix host.inventory_defaults --fix` for inventory keys, add `allow:` for copies their pending changes remove.
3. Rollback: `skip: [framework_copies: "reason"]` in the preset.
