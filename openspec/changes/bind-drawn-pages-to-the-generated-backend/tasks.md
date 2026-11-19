## 0. Owner answers (2026-11-19)

- Generators: "Да! У нас уже есть они, чего конкретно не хватает? У нас уже есть proposals по этому поводу, проверь и засинхроризируйся". What is missing is binding drawn pages and self-explaining probe findings. The `/owner` list (L5) and the warm node (L6) stay in `accelerate-the-build-agent`, and template ownership stays in `keep-the-generator-off-templates-it-did-not-write`.
- "Да, создавай все и approve".

## 1. Bind an operation

- [ ] 1.1 Write `platform/FR-311/S1`–`S3` red in `packages/lagrange_gen/test/lagrange_gen/bind_operation_test.exs`. Then add `lagrange_gen.bind.operation` by D1–D2. Verify S1–S3. Property: for all generated templates around one form, the bytes outside the edited spans are equal before and after.

## 2. Bind the accounts

- [ ] 2.1 Write `platform/FR-312/S1`–`S2` red in `packages/lagrange_gen/test/lagrange_gen/bind_accounts_test.exs`. Then add `lagrange_gen.bind.accounts` by D3. Verify S1–S2 as a journey through a generated application: sign up with a name, sign out, sign in with a wrong password and see the refusal with the email kept, then sign in.

## 3. Probe findings

- [ ] 3.1 Add `rule` and `fix` to every probe finding, and the generated rule table in `packages/lagrange_app/usage-rules.md`, by D4 (`platform/FR-313`). Verify S1–S2 in `packages/lagrange_app/test/lagrange_app/probe_findings_test.exs`. Oracle: deleting one row from the table makes S2 fail, naming it.

## 4. Gates

- [ ] 4.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm that `platform/FR-311`–`FR-313` are still this change's. `platform/FR-314` was reserved and left unused. Then run `mix precommit`, `mix openspec.check` and `openspec validate bind-drawn-pages-to-the-generated-backend --strict`. Verify that each exits 0.
  {no-behavior: gate runs; no logic}
