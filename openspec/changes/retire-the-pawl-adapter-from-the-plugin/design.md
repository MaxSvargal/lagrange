## Context

The pawl adapter (`priv/claude_plugin/pawl/conf.sh`, 498 bytes) defines
two shell functions, `pawl_gates` and `pawl_quarantine_pattern`, for a
product that drove pawl with gatehouse's gates. The 0.1.0 CHANGELOG
introduced it. Since then the platform moved its loop into
`lagrange_loop` (`mix lagrange.loop setup | run | status | log |
answer`), and the shipped skills (`lagrange-orchestrator`,
`lagrange-lane-protocol`, `lagrange-reviewer`) name only that loop.

## Decisions

### D1. Retire the files, do not keep them

Keeping the adapter would need a reason a product still runs pawl
against Lagrange's gates. None is open: no change in `openspec/changes/`
names pawl as a consumer, and RESHER, the one product that ran it, is
moving to `mix lagrange.loop` under
`review-and-land-a-finished-change`. Kept, the file is a second gate
list with no test against `Ops.Gates`, and the usage rule sends
product agents to it. Removed, a product that still wants it has the
file in its own tree already, since the instruction was to copy it.

### D2. A test, not a reviewer, keeps it out

`platform/FR-220` reads every file under the plugin's shipped roots
(`.claude-plugin/`, `priv/claude_plugin/`, `usage-rules.md`,
`usage-rules/`) and fails on the word pawl, case-insensitive. The
CHANGELOG is history and is excluded; so are archived changes.

### D3. Migration note in the Breaking section

`gatehouse_openspec` is at 0.1.0 with an "Unreleased / Breaking"
section. The removal goes there with one line of migration: delete
`.loop/conf.sh` if it came from the template, and run `mix
lagrange.loop setup`.

## Reuse record

- `test/claude_plugin_test.exs` already reads the shipped plugin files
  for `coding-loop/FR-120` and `verification/FR-1061`. The new scenarios
  go in their own `test/shipped_plugin_loop_test.exs`: `test_integrity`
  fails an existing test file changed with no `lib/` or `priv/` change,
  which a test-first task is.
- `principles_template_test.exs` already lists pawl among product names
  for `platform/FR-215`; this change does not duplicate that check, which
  covers only the principles template.

## Enforcement

`platform/FR-220/S1` in `test/shipped_plugin_loop_test.exs`, run by
`package_tests` in `mix precommit`.

## Risks

- A product that copied the adapter keeps a stale file. The migration
  note names it; nothing in Lagrange reads it.

## Open Questions

None.
