## Context

Measured on `main` 2026-11-13: `openspec validate --all --strict` reports
262 passed, 4 failed (266 items). The three `TBD` Purposes were written by
the archives of `split-the-agents-specs-by-owner`,
`give-tests-their-context-by-declaration` and
`split-the-studio-shell-spec-by-owner`. The `model-access` warnings are
the only three of its 64 requirements without `SHALL` or `MUST`.

## Decisions

### D1. The three Purposes

Replaced in the archive commit, one sentence each:

- `engine`: the run engine, which runs a declared flow and records what
  each stage did, and the rules that keep the engine free of any product.
- `testing`: how a test is written, what it declares and how it runs, and
  the gates and ratchets that grade tests.
- `web-shell`: the screens and components the shell draws for every
  product, and the rules that keep shell source free of any product.

Rewording at archive is allowed when a neighbouring change has changed the
capability's subject; the sentence must still name what the capability is
for.

### D2. Why a delta for model-access and not for the others

A Purpose cannot be changed by a delta (see Why), so the three Purposes are
an archive-commit edit, the routine `split-the-testing-capability` D6 uses.
The `model-access` texts are requirement text, which a MODIFIED delta
carries, and the lock digest follows through `mix gatehouse.openspec.lock
--write`.

### D3. The `SHALL` edits

- `015-FR-005`: "No caller outside this domain may obtain" becomes "No
  caller outside this domain SHALL obtain".
- `model-access/FR-005`: "`tenant_ref` is an opaque string" becomes
  "`tenant_ref` SHALL be an opaque string".
- `model-access/FR-006`: "`credential_funding_source/2` and
  `credential_problem/2` read with `authorize?: false`" becomes "... SHALL
  read with `authorize?: false`".

No other word changes.
