## Decisions

- **Outbox, because it is transactional.** The run row and its job are
  inserted in the caller's transaction, which is the transactional-outbox
  pattern.
- **A migration pair per product**, on the `move-the-old-slot-framework-names`
  pattern: the rename in release N, an idempotent rerun in N+1. It rewrites
  `oban_jobs.worker` for jobs in `available`, `scheduled` and `retryable`
  only; finished jobs keep the old name as history.
- **The old worker module delegates for one pin.** A rolling deploy runs an
  old node beside a new one; the old node enqueues under the old name after
  the expansion migration ran. The delegating worker runs those jobs, and
  the contraction in N+1 renames any left.

## Other misleading names, with evidence

- `Lagrange.Platform.Application` lives in `lagrange_model_access`
  (`model_access/platform_application.ex:1`). It moves to the kernel
  package in `split-the-platform-package`.
- `Lagrange.Platform.Ports.*` (`model_access/platform_ports/*.ex`) are
  model access's ports, not the platform's. They move with
  `Platform.Application`.
- Product words appear in the framework:
  - `Passkeys.relying_party(:studio)` (`accounts.ex:47`);
  - `Operators.studio_account/1` and `ProvisionStudioAccount`
    (`accounts/user.ex:588-589`);
  - 92 mentions of "studio" in 31 `lagrange_platform/lib` files.

  "Studio" is axonn's product surface. In a second product it becomes the
  product's own sign-in. This belongs to `own-names-by-their-reader`'s
  product-identity class, and is listed there as follow-up work.
- `Lagrange.Verification` lives in `lagrange_resource` and in
  `lagrange_platform`, 4 modules each. These are two modules of one name
  in two packages.

## Reuse record

- `defdelegate` for the alias module.
- The stored-name migration pattern from `20261028000000_move_framework_names`.

## Enforcement

The `platform/FR-021` tests pass unchanged. A migration test renames a
fixture job.

## Risks / Trade-offs

- **Jobs enqueued under the old name during the deploy.** Mitigation:
  the delegating old worker, then the contraction release.
- **Rollback to the old pin after the expansion ran.** The old code has no
  `Lagrange.Outbox.Workers.RunEffect`; its renamed jobs fail as unknown
  workers. Mitigation: the migration's `down` renames them back, and the
  rollback runs it before switching the release.
- **Re-run.** Both migrations match on the old name only, so a second run
  changes no row.
