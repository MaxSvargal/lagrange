## 0. Person step

- [x] 0.1 Apply `person/001-principle-xiii-generic-is-platform.patch` to `packages/gatehouse_openspec/priv/openspec/principles.md` and commit it with `Approved-By: person`, naming the owner's 2026-12-07 request. Verify `git grep -n "Generic is platform" packages/gatehouse_openspec/priv/openspec/principles.md` prints rule 1. {no-behavior: a principle text, checked by its `git grep`} {tokens: 5000}
  Fault-injection: none run; a principle text, checked by its `git grep`
  Caught-by: the `git grep` in this task

## 1. The check

- [x] 1.1 Write `verification/FR-058/S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/consumers_test.exs`, then let `Gatehouse.OpenSpec.Consumers` pass one consumer with a non-empty `Generic:` line and stop counting a `Generic:` bullet as a consumer. {tokens: 15000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/consumers_test.exs` (7 tests green).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/consumers.ex -- a `Generic:` line followed by a newline read as text
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/consumers_test.exs:82 -- "one consumer passes with a Generic line and fails with an empty one"

## 2. Every statement of the rule

- [x] 2.1 Write ADR 0016 and the `Amended by:` lines of ADR 0012 and 0013; update the `lagrange` schema's proposal instruction and template, `openspec/config.yaml` and the core's rule 6 in `docs/agents/conventions.md`. Verify `git grep -n "second consumer needs it"` prints nothing outside `openspec/changes` and `openspec/adr`. {no-behavior: documents only, checked by its `git grep`} {tokens: 10000}
  Fault-injection: none run; documents only, checked by its `git grep`
  Caught-by: the `git grep` in this task
- [x] 2.2 In Axonn, change `apps/axonn/dev/mix_tasks/openspec_check/consumers.ex` and its promoted test the same way, and restate the rule in its `openspec/config.yaml`, `docs/agents/conventions.md` and `run-simple-projects-on-the-platform` (D7, D21 rule 6). {no-behavior: in Lagrange; the code, its fault injection and its test are in Axonn's tree} {tokens: 15000}
  Fault-injection: apps/axonn/dev/mix_tasks/openspec_check/consumers.ex -- a `Generic:` bullet counted as a second consumer
  Caught-by: apps/axonn/test/promoted/extract_platform_features_from_products/consumers_check_test.exs -- "one consumer passes with a Generic line and fails with an empty one"
