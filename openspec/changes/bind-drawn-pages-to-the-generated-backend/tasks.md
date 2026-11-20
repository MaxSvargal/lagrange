## 0. Owner answers (2026-11-19)

- Generators: "Yes! We already have them; what exactly is missing? We already have proposals about this; check and sync up". What is missing is binding drawn pages and self-explaining probe findings. The `/owner` list (L5) and the warm node (L6) stay in `accelerate-the-build-agent`, and template ownership stays in `keep-the-generator-off-templates-it-did-not-write`.
- "Yes, create them all and approve".

## 1. Bind an operation

- [x] 1.1 Write `platform/FR-311/S1`–`S3` red in `packages/lagrange_gen/test/lagrange_gen/bind_operation_test.exs`. Then add `lagrange_gen.bind.operation` by D1–D2. Verify S1–S3. Property: for all generated templates around one form, the bytes outside the edited spans are equal before and after.
  Fault-injection: `Bind.renamed/1` renames no input.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/bind_operation_test.exs`.

## 2. Bind the accounts

- [x] 2.1 Write `platform/FR-312/S1`–`S2` red in `packages/lagrange_gen/test/lagrange_gen/bind_accounts_test.exs`. Then add `lagrange_gen.bind.accounts` by D3. Verify S1–S2 as a journey through a generated application: sign up with a name, sign out, sign in with a wrong password and see the refusal with the email kept, then sign in.
  Fault-injection: the email input is left without `value={assigns[:email]}`.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/bind_accounts_test.exs`.

## 3. Probe findings

- [x] 3.1 Add `rule` and `fix` to every probe finding, and the generated rule table in `packages/lagrange_app/usage-rules.md`, by D4 (`platform/FR-313`). Verify S1–S2 in `packages/lagrange_app/test/lagrange_app/probe_findings_test.exs`. Oracle: deleting one row from the table makes S2 fail, naming it.
  Fault-injection: the `toggle_kept` row is deleted from the rule table in `usage-rules.md`.
  Caught-by: `packages/lagrange_app/test/lagrange_app/probe_findings_test.exs`.

## 4. Gates

- [x] 4.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm that `platform/FR-311`–`FR-313` are still this change's. `platform/FR-314` was reserved and left unused. Then run `mix precommit`, `mix openspec.check` and `openspec validate bind-drawn-pages-to-the-generated-backend --strict`. Verify that each exits 0.
  {no-behavior: gate runs; no logic}
  Fault-injection: none; gate runs only.
  Caught-by: `mix precommit` and `mix openspec.check`.
