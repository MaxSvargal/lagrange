## Why

An audit of Axonn on 2026-11-12 found generic tooling copied from or diverged against the framework in four places: the gate engine (`move-the-gate-engines-into-gatehouse`), the suite ledgers (`move-the-suite-ledgers-into-gatehouse`), the push-deploy rehearsal (`rehearse-a-push-deploy-in-lagrange-host`) and the loop (`run-a-products-agents-on-the-one-loop`). Several copies kept the framework's module name with different content (`Ops.Gates.SourceRules.Core`, `Ops.PackageTests`), and some live outside `ops/` (`.claude/hooks`, `ops/ansible/molecule`). `keep-one-copy-of-the-tooling`'s `testing/FR-927` would catch a same-path file under `ops/` only, so most of these would pass it. Axonn's inventory also repeats role defaults, which then hide a changed default from that product.

## What Changes

- **A product copy of a framework file or module is flagged** (`testing/FR-1204`): a gatehouse step `framework_copies` compares the product's tree with the framework dependency's shipped files by path, by `defmodule` name, and by near-identical content (normalized lines, at or above a configured share), and fails naming both sides unless `.gatehouse.exs` records a reason for that path. It implements `testing/FR-927` as its path case, so `keep-one-copy-of-the-tooling` task 2.4 hands off here (SCR-002 there).
- **An inventory key equal to its role default is reported** (`deployment/FR-316`): a new `mix host.inventory_defaults` reports each product inventory key whose value equals the default of the package role that declares it, and `mix host.inventory_defaults --fix` (the fix of a preset step `inventory_defaults`) removes it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: the copy gate widens from same path under `ops/` to path, module name and content anywhere in the product.
- `deployment`: `mix host.inventory_defaults` reports redundant inventory keys.

## Impact

- `gatehouse`: `Gatehouse.FrameworkCopies` and its step, with `framework_copies: [roots:, share:, allow:]` in `.gatehouse.exs`; added to the product preset's precommit, run whole when a file under `roots:` changes.
- `lagrange_host`: `LagrangeHost.Inventory` compares group and host vars with role defaults; a new `mix host.inventory_defaults [--fix]` task and the preset step `inventory_defaults` whose fix runs it.
- Axonn and Reelsberry: entries in `allow:` for any copy kept on purpose, and their redundant inventory keys removed.

## Non-Goals

- Moving the copies themselves: the four changes named above.
- Comparing a product with another product.
- Inventory keys no package role declares.

## Assumptions

- The framework dependency's shipped files are those under `deps/lagrange` that its packages' `mix.exs` `package: [files:]` lists, or the whole package directory when unset.
- A share of 0.8 normalized lines separates a copy from code that only follows a common shape; task 1.1 measures it on Axonn.

## Consumers

- Axonn's `ops/lib/gates/source_rules/core.ex` (same module name as gatehouse's, different rules) and `ops/ansible/inventory/group_vars/all/*.yml` are what this finds today.
  Cost: one gatehouse step and one inventory comparison.
  Escape hatch: `framework_copies: [allow: [{path, reason}]]`; a deliberate inventory key equal to a default is kept with `# keep: reason` on its line.
- Reelsberry runs both with the preset and `mix host.inventory_defaults`.
