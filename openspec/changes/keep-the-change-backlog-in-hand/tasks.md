## 1. The report

- [ ] 1.1 Write `verification/FR-9123/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/backlog_hygiene_test.exs` with a fixture tree, red on the base, which has no `--hygiene`. Then add the report of design D2. Fault-injection plan: compare names by their first word; `name-the-host` pairs with nothing but a fixture `bound-the-host` does, and S1 fails. Oracle: printing each pair twice fails S1's count. {tokens: 25000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/backlog_hygiene_test.exs` green.

## 2. Archive by rule

- [ ] 2.1 Write `verification/FR-9124/S1` first in `packages/lagrange_loop/test/lagrange/loop/steward_backlog_test.exs` with `Lagrange.Loop.Test.StewardCase`, red on the base, which archives nothing. Then add the policy's `backlog` entry and the archive of design D3. Fault-injection plan: skip the `archive_ready` check; the second change is archived and S1 fails. Oracle: archiving a change a live loop runs fails a sibling case. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_backlog_test.exs` green.

## 3. The draft cap

- [ ] 3.1 Write `verification/FR-9125/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/draft_cap_test.exs`, red on the base, which accepts both. Then add the check of design D4 to the `openspec` precommit step. Fault-injection plan: count person drafts too; the second commit is refused and S1 fails. Oracle: counting the staged tree instead of main fails S1's tenth-draft case. {tokens: 20000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/draft_cap_test.exs` green.

## 4. Gates

- [ ] 4.1 Run `mix openspec.check` and `openspec validate keep-the-change-backlog-in-hand --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000}
