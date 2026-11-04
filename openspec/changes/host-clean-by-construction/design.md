## Context

See proposal.md, Why. The facts the design rests on, read on `main` at ca0233f7:

- `Lagrange.Observability.Alert` holds `rule`, `state` (`firing`/`resolved`), `burn`, `fired_at`, `resolved_at` and `transition_key`, with actions `fire` (an upsert per rule), `observe` and `resolve`, and a `notify_operators` effect on fire. Nothing records how an alert is meant to resolve.
- `fire_alert!` has three callers. `Lagrange.Hosting.OutageNotice` fires `site.down:` and `site.back:`, and since 3ea2f2ea its `settle/1` resolves back notices itself. `Lagrange.Hosting.StrandedSandboxes` (`stranded_sandboxes.ex:54`) resolves when its condition clears. `Lagrange.Observability.Objectives` (`objectives.ex:130`) resolves when the burn falls.
- `mix host.deploy` (`packages/lagrange_host/lib/mix/tasks/host.deploy.ex`) runs the deploy, then `host.status`, and exits 3 for a good cutover whose later check failed. It reads no logs. `LagrangeHost.Logs` already builds the `journalctl` command for a unit and a window.
- The locale warning was fixed by `Environment=LANG=C.UTF-8` in `lagrange_hosting/priv/ansible/roles/sandbox_confinement/templates/ex-sandbox-gateway.service.j2:12`; nothing would have caught a second one.
- `Lagrange.Hosting.Reconcile.reconcile_sandboxes/1` (`reconcile.ex:51`), `stop_unclaimed/1` (`:75`) and `terminate_orphans/2` act on every listed sandbox no record claims. `ExSandbox.Sandbox` defaults `listed: true` (`deps/ex_sandbox/lib/ex_sandbox/sandbox.ex:123`). `LagrangeBrowser.BrowserSandbox` sets `listed: false` (`browser_sandbox.ex:389`). Hosting builds its sandboxes in `provision.ex:138`. `Lagrange.Hosting.Extension` (`extension.ex:35`) sets the Docker owner label per product.
- `Lagrange.Engine.StageLease.bulk_records/3` (`stage_lease.ex:100`) calls `Ash.bulk_update!` with `strategy: :atomic, return_records?: true` and no `return_errors?`. `StageLeases.guarded/2` logs "agents: stage lease ... skipped: ..." with whatever came back. No package under `packages/*/lib` passes `return_errors?: true`.
- `RunEvent`'s `create :emit` (`run_event.ex:357`) takes `:payload` as `:map` (`:221`). `Manifest.record/2` (`manifest.ex:127`) calls `Lagrange.Engine.record_manifest` and logs "could not record its manifest" when it raises. No engine code handles NUL.

## Goals / Non-Goals

**Goals:** every alert has a resolver at the moment it fires; a deploy that leaves the host logging errors or warnings does not read green; reconciliation cannot destroy another part's sandbox; a bulk failure's warning names its cause; a NUL byte costs one replacement character, not a row.

**Non-Goals:** traces after deploy; ex_sandbox's own default; NUL in columns other than run event payloads and manifests.

## Decisions

### D1. `resolves` on the alert, required at fire

`Alert` gains `resolves` (`:condition` or `:notice`, `allow_nil?: false`), accepted by `fire` and added to its `upsert_fields`. A notice sweep (an Oban cron worker in observability, reusing the existing operator-notification delivery record) resolves firing `:notice` alerts whose notification is delivered, through the existing `resolve` action, so `resolved_at` and `transition_key` behave as today. `OutageNotice.settle/1` is deleted once the sweep owns back notices. Alternative: a timeout per rule. Rejected: a notice is done when the operator has it, not after a guessed delay.

A source rule fails a `fire_alert!` call or a `fire` action call whose arguments carry no literal `resolves:`. The attribute alone already fails at runtime; the rule moves that failure to the gate.

### D2. A log read after cutover

After `host.status` passes, `mix host.deploy` reads the journal of the product's release unit and the platform's units (`ex-sandbox-gateway`, the gateway and the backup units the hosting record lists) from cutover to cutover plus the settle window, through `LagrangeHost.Logs`. A line counts when journald priority is warning or worse, or when it matches the Elixir logger's `[warning]` or `[error]` prefix. The product's accepted rows live in `ops/host_accepted_logs.tsv` with `unit`, `pattern` and `reason`; a row without a reason fails before the push. Exit 3 is reused so a caller that already treats it as "cut over, do not redeploy" needs no change.

### D3. Reconciliation sees only hosting's sandboxes

`Lagrange.Hosting.Provision` stays the only platform builder of a listed sandbox. The source rule fails any `%ExSandbox.Sandbox{}` literal or `ExSandbox.Sandbox.new/1` call outside `provision.ex` whose fields do not set `listed: false`. Reconcile additionally filters its listing by the product's owner stamp, which ex_sandbox's Docker driver already applies; S3 proves the filter rather than adding one. Flipping ex_sandbox's default to unlisted is upstream work and is out of scope.

### D4. Bulk calls ask for their errors

`StageLease.bulk_records/3` passes `return_errors?: true` and, on `%Ash.BulkResult{status: :error, errors: errors}`, returns `{:error, errors}` so `guarded/2` logs the first error's message. A source rule fails any `Ash.bulk_create`, `bulk_update` or `bulk_destroy` call in `packages/*/lib` whose options do not include `return_errors?: true`.

### D5. One NUL-replacing change on two actions

An Ash change, `Lagrange.Engine.Changes.ReplaceNul`, walks the listed map attributes and replaces `<<0>>` with U+FFFD in every binary key and value at any depth. `RunEvent.emit` and the stage action behind `record_manifest` both use it. The manifest digest is computed after the change so it matches what is stored. Alternative: escape NUL as `\u0000` text. Rejected: a reader would see an escape sequence it has to decode, and the digest would differ from the visible value anyway.

### Enforcement

FR-012 by the `resolves` attribute's `allow_nil?: false` at runtime and the alert source rule in precommit; FR-221 by `mix host.deploy` itself; FR-001 by the reconcile tests and the unlisted-sandbox source rule; FR-549 by the bulk source rule; FR-550 by the change on both actions and a stream_data property test.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Alert` `resolve` action | Reused by the sweep; no second resolution path. |
| `OutageNotice.settle/1` | Deleted once the sweep resolves back notices. |
| Operator notification delivery record | Reused as the sweep's "delivered" signal. |
| `LagrangeHost.Logs` | Reused for the journal read. |
| `mix host.deploy` exit 3 | Reused for "cut over, logs not clean". |
| `ops/lib/gates/source_rules/` | Extended with three rules on the existing rule shape. |
| ex_sandbox owner label | Reused as reconcile's product filter. |
| `Ash.bulk_update!` `return_errors?` | Reused; no wrapper module. |

## Risks / Trade-offs

- [A noisy unit makes every deploy exit 3] → That is the signal; the accepted-log row with a reason is the escape, and its reason is reviewed.
- [The alert source rule misses a call built from a variable keyword list] → The runtime `allow_nil?: false` still fails it on first fire, in tests.
- [U+FFFD loses the exact bytes of a transcript] → Accepted; NUL never renders and Postgres cannot store it in text.

## Migration Plan

Lands in Lagrange; `resolves` gets a migration that backfills `:condition` for existing rows and `:notice` for `site.back:` rules. Axonn and Reelsberry take it through `mix lagrange.upgrade`; any product `fire_alert!` call fails precommit until it declares. Rollback is a revert plus the down migration.
