## Context

Hosted CI is not available: GitHub Actions is blocked by billing and there
is no GitLab remote. The local pre-push hook is the runner.

## Decisions

- **Report, not fail.** Failing would make the framework's author fix the
  product before landing, which the one-pin fallbacks are meant to avoid.
  The report names the commit, so the fix is filed the same day.
- **`LAGRANGE_PATH`, not a pin edit.** Both products read it, so the canary
  leaves their trees clean.
- **Product checkouts are copies.** It clones into `tmp/canary/` so a
  developer's own product checkout is untouched.

## Reuse record

- `LAGRANGE_PATH`, each product's `precommit`, the gate step report shape.

## Enforcement

Test keyed `testing/FR-295/S1` with a fixture product that fails to compile.

## Risks / Trade-offs

- **Slower trunk pushes.** Mitigation: warm `_build` per product under
  `tmp/canary/`, and skip a product whose used packages the diff did not
  touch.
- **When hosted CI returns**, the same task runs as a scheduled job.
