## 1. The report

- [x] 1.1 Write `verification/FR-9125/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/backlog_hygiene_test.exs` with a fixture tree, red on the base, which has no `--hygiene`. Then add the report of design D2. Fault-injection plan: compare names by their first word; `name-the-host` pairs with nothing but a fixture `bound-the-host` does, and S1 fails. Oracle: printing each pair twice fails S1's count. {tokens: 25000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/backlog_hygiene_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/backlog_hygiene.ex -- compared names by their first word; printed each pair twice
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/backlog_hygiene_test.exs:33 -- S1, 1 of 3 red under each fault; red on the base, which has no such command
  Notes: the pair threshold is 30.0 (SCR-001); on 742 open changes it names 66 pairs and no stale change.

## 2. Archive by rule

- [x] 2.1 Write `verification/FR-9126/S1` first in `packages/lagrange_loop/test/lagrange/loop/steward_backlog_test.exs` with `Lagrange.Loop.Test.StewardCase`, red on the base, which archives nothing. Then add the policy's `backlog` entry and the archive of design D3. Fault-injection plan: skip the `archive_ready` check; the second change is archived and S1 fails. Oracle: archiving a change a live loop runs fails a sibling case. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_backlog_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/backlog.ex -- ignored the `archive_ready` reasons; then ignored the live loops
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_backlog_test.exs:76 -- S1 for the first and the live-loop case for the second, 1 of 3 red each
  Notes: the pass runs only where a policy names the repository in `backlog`. All archives of a day land as one line of commits, since each writes the one index.

## 3. Gates

- [x] 3.1 Run `mix openspec.check` and `openspec validate keep-the-change-backlog-in-hand --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
  Notes: both exited 0 on 2026-12-30.
