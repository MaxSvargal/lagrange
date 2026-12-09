## Context

`Lagrange.Loop.Prompt` keeps the coder's system prompt as a constant, so every session starts from the same cached prefix (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:2-8`). The platform's `source_rules` list sits inside it (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:39-47`).

## Evidence

RESHER 231/1.1, 2026-12-09: the sonnet coder's new test used `Resher.DataCase`. `new_tests_on_kit_test.exs` refused it with "a new test file uses `LagrangeTestKit.DataCase`, not the wrapper `Resher.DataCase`". The fix took one more precommit run.

## Decisions

- **One line per rule, from config.** `loop: [coder_rules: [{"kit_case", "a new test file uses `LagrangeTestKit.DataCase`, never `Resher.DataCase`"}]]`. The name matches the refusing step or test so a reader can find it.
- **Appended to the system prompt, per product.** The prompt stays one stable string per product and loop start, so the cache prefix holds.
- **Bounded.** The configuration refuses more than 30 rules or a rule over 200 characters, which keeps the guard of 1500 tokens.

## Risks / Trade-offs

- [The list drifts from the product's checks] -> each rule names its check. A rule whose check is gone is a reviewer finding.

## Forward review

### Related changes

- `give-loop-coders-a-haiku-scout-and-a-stable-prefix`: independent. It keeps the prefix stable; this change adds a stable per-product part to it.
- `brief-thin-tasks-for-sonnet`: independent. Briefs fill in a task; this change states a product's rules for every task.

### Options

Two-way door: an empty list leaves today's prompt.

### Load and time budget

The prompt is built once per loop start. At most 30 lines are added.

### Complexity

Linear in the rules.

### Resource bounds

At most 30 rules of 200 characters, refused at configuration load.

### Recursion and re-entry

None.

### Failure and degraded mode

A malformed `coder_rules:` refuses the loop's configuration at load, naming the entry, as other `loop:` settings do (`packages/lagrange_loop/lib/lagrange/loop/config.ex:319`).

### Security and tenancy

The text is from the product's own config. No tenant data.

### Public interface

`loop: [coder_rules: [{name, fix}]]`.

### Observability

Metric `first_commit_refusals_on_product_rules`, from task-commit refusal events whose step or test name is in `coder_rules`.

### Second and third step

If the metric falls, the same list can feed the reviewer prompt.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:13-47`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:319`.
