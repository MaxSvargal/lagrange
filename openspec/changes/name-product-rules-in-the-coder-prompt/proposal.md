## Why

On 2026-12-09, a sonnet coder wrote RESHER 231/1.1 and added a test file on the wrapper `Resher.DataCase`. RESHER's own check `test/suite/new_tests_on_kit_test.exs` (change 219) refuses that in a new file. The commit went red after a 2-minute precommit, and a second turn fixed one line.

The coder's system prompt lists the platform's `source_rules` with each one's fix (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:39-47`), so a coder writes them right the first time. A product's own rules have no such place. `route-each-task-by-its-tier` moves most coder turns to sonnet and haiku, which follow a stated rule well and infer an unstated one badly.

## What Changes

- **`coding-loop/FR-2179`: the coder prompt names the product's rules.**
  - A product lists rules under `loop: [coder_rules: [...]]`, each a name and its fix in one line.
  - The coder's system prompt appends them after the platform's `source_rules` list.
  - The list is read once per loop start, so every session of a product keeps the same cached prefix.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2179` (added).

## Non-Goals

- Reading the product's docs into the prompt. The rules are one line each. The docs stay where the coder reads them on demand.
- Enforcing the rules. The product's gate does that today.

## Metric

- `first_commit_refusals_on_product_rules`: task commits refused by a step the product names in `coder_rules`, per 100 task commits.
  - Baseline: measured over the first two weeks after landing, from refusal events. The proxy is RESHER 231/1.1 (1 of 1).
  - Target: half of the baseline in the third two-week window.
  - Guard: the system prompt grows by at most 1500 tokens.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`: the system prompt takes the product's rules.
- `packages/lagrange_loop/lib/lagrange/loop/config.ex`: the `coder_rules:` setting.
- Products: RESHER lists its kit-case and protects-header rules (a follow-up in RESHER).
