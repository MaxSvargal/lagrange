## 1. The check (`gates/FR-065`)

- [ ] 1.1 Write `gates/FR-065/S1`, `S2`, `S3` and `S5` first in `packages/gatehouse/test/gatehouse/protected_paths_test.exs` with git fixtures and the installed hooks; red on the base. Then add the protected-path check with its floor (design D1, D2) and call it from `commit-msg`. Verify the new test and `githooks_test.exs`. Oracle: routing the result through `Actor.outcome/3` fails S2. {tokens: 40000}
- [ ] 1.2 After 1.1, write `gates/FR-065/S4` first in the same file with a commit made under `core.hooksPath=/dev/null`; red on the base. Then check the pushed commit range in `pre-push` (design D3). Verify the file. Oracle: checking only the head commit fails S4. {tokens: 25000} {tier: standard}

## 2. Settings

- [ ] 2.1 {person: person/001-add-the-protected-paths-setting.md} Add `protected: [paths: ["config/readonly_paths.txt", ".githooks/**", ".claude/hooks/**", "packages/gatehouse/priv/githooks/**"]]` to `.gatehouse.exs` in a commit with `Approved-By: person`. Verify `mix precommit`. {tokens: 5000}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate refuse-a-protected-path-commit-without-a-person --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
