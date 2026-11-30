## Context

The kits check exists as `LagrangeTestKit.Kit.check/1` and returns
findings; its only callers are tests.

## Goals / Non-Goals

Goal: the check runs in the gate without a person. Non-goal: new parts.

## Decisions

### 1. A mix task, as the inventory has

`mix lagrange_test_kit.kits` loads the project's applications, calls
`check/1` with them and prints `LagrangeTestKit.Kit` findings, one line
each. It reads `kits: :gate` through `LagrangeTestKit.Config`, as the
inventory reads `inventory: :gate`.

### 2. The step

`Ops.Gates` adds `kits` to the checks lane in Lagrange's workspace with
gate mode on; the product preset adds it reporting.

## Evidence

- `packages/lagrange_test_kit/lib/lagrange_test_kit/kit.ex:91`: `check/1`
  exists; `git grep "Kit.check"` on `lane/derive2-1125` finds only tests.
- `openspec/changes/archive/2026-12-01-derive-verification-from-declarations/design.md:174`:
  the design names a gate step that no task adds.

## Risks / Trade-offs

- A new extension in a package fails the gate until a kit covers it;
  report mode is the default for products.
