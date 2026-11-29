## Context

`verification/FR-1187` refuses an approval of a change with tasks and no
contract unless `skip_specs: true` (`approve.ex:176-187`). A product whose
precommit runs a contract check on every task (RESHER's
`resher.contract.verify`, which exits 3 with no contract) needs the stricter
rule, and needs a clean way for a change to say it has none.

## Goals / Non-Goals

Goal: the platform's approval can enforce the product's rule, so the product
can drop its own approval task. Non-goal: changing the default for products
that rely on the `skip_specs` exemption, Lagrange included.

## Decisions

### D1. One setting with two values

`contract_required:` takes `:unless_skip_specs` (default) or `:tasks`.
Under `:tasks` the `skip_specs` test in `contract_refusal/3` is dropped. A
task line is what `Tasks.parse/1` returns today (`approve.ex:180`), which
counts a `{no-behavior: ...}` task too, as RESHER's 224 D1 requires.

Rejected: a boolean `contract_for_skip_specs: true`. It names the exemption,
not the rule, and a third value (for example, only behaviour tasks) would
need a second key.

### D2. `contract: none`

A change declares `contract: none` in `.openspec.yaml`, next to `status:`
and `skip_specs:`. The approval then passes and its output carries the note
`contract: none`. Declaring it while `contract.yaml` or the proposed contract
exists is refused as `approve.contract_none_with_contract`: one of the two
statements is false. The key is read under either setting value, so the
both-present refusal protects products on the default too.

Rejected: an empty `contract.yaml` as the declaration. It needs a person's
approval of a file whose only content is a refusal, and it reads as a
contract.

### D3. The refusal names the way out

Under `:tasks` the refusal text of `approve.no_contract` adds `or declare
contract: none in .openspec.yaml`, so the planner sees both fixes.

## Evidence

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:176-187`:
  `contract_refusal/3`, with the fixed `skip_specs` exemption at `:179`.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex:25-45`: the
  `openspec:` defaults; no key about which changes need a contract.
- `openspec/specs/spec-process/spec.md`, `verification/FR-1187` S2: a
  `skip_specs: true` draft with no contract is approved.
- RESHER `224-refuse-approval-without-a-contract`, design.md Evidence:
  `resher@3affbe59:mix.exs:235` (the `resher.contract.verify --allow-remaining` precommit
  step), `resher@3affbe59:tools/mix/tasks/resher.contract.verify.ex:95-105` (exit 3 with no
  contract), and the approval commits `99490189` (220), `f5dc0f74` (202),
  `e6015164` (221), `8f430a98` (222), each moving no contract. MEASURED
  2026-11-23: run `00b9075f` (task 1.1 of 220) parked by that step.

## Risks / Trade-offs

- A product that turns on `:tasks` refuses its open drafts with tasks and no
  contract on their next approval; the refusal names both fixes (D3).
