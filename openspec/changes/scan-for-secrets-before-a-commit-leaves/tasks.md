## 1. The step

- [ ] 1.1 Pin `gitleaks` in `mise.toml`. Write `verification/FR-1182/S1` to `S4` first in `packages/gatehouse/test/gatehouse/secrets_test.exs` over a fixture repository; they are red on `main`, where no `secrets` step exists. Then add `Gatehouse.Secrets`, `step(:secrets)` and the planner row of design D2, with the reason check of D4 and the skip of D3. Verify S1 to S4. Oracle: dropping `--redact`, or printing the report's `Secret` field, fails S1 on its no-value assertion; accepting an allowlist with an empty `description` fails S3.
- [ ] 1.2 After task 3, add `secrets` to Lagrange's precommit in `ops/lib/gates.ex` and to the product preset's precommit. Write `verification/FR-1182/S5` first. Verify S5 and `testing/FR-1132/S1`. Oracle: leaving `:secrets` out of `@product_precommit` fails S5. {tier: standard}

## 2. The push

- [ ] 2.1 Write `verification/FR-1183/S1` to `S3` first in `ops/test/pre_push_secrets_test.exs` with a bare fixture remote, beside `ops/test/pre_push_hook_test.exs`. Then add `mix gatehouse.secrets --range` and the hook lines of design D2. Verify S1 to S3 and the existing pre-push tests. Oracle: scanning only the range's last tree, not each commit, fails S1; scanning commits the remote already holds fails S2. {tier: standard}

## 3. The baseline

- [ ] 3.1 Run `gitleaks dir` over the tracked tree and `gitleaks git` over the full history of Lagrange with `--redact`. Allowlist each test fixture in `.gitleaks.toml` with a reason. Report anything that is not a fixture to the owner as a security item, naming the commit, path and rule but not the value, and record the scan time of a ten-commit range under this task. {no-behavior: a one-time scan and an allowlist file} {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate scan-for-secrets-before-a-commit-leaves --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
