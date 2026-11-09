## Context

See proposal.md, Why. The facts the design rests on, read on `main` at ca0233f7:

- `Lagrange.Observability.Alert` holds `rule`, `state` (`firing`/`resolved`), `burn`, `fired_at`, `resolved_at` and `transition_key`, with actions `fire` (an upsert per rule), `observe` and `resolve`, and a `notify_operators` effect on fire. Nothing records how an alert is meant to resolve.
- `fire_alert!` has three callers. `Lagrange.Hosting.OutageNotice` fires `site.down:` and `site.back:`, and since 3ea2f2ea its `settle/1` resolves back notices itself. `Lagrange.Hosting.StrandedSandboxes` (`stranded_sandboxes.ex:54`) resolves when its condition clears. `Lagrange.Observability.Objectives` (`objectives.ex:130`) resolves when the burn falls.
- `mix host.deploy` (`packages/lagrange_host/lib/mix/tasks/host.deploy.ex`) runs the deploy, then `host.status`, and exits 3 for a good cutover whose later check failed. It reads no logs. `LagrangeHost.Logs` already builds the `journalctl` command for a unit and a window.
- The locale warning was fixed by `Environment=LANG=C.UTF-8` in `lagrange_hosting/priv/ansible/roles/sandbox_confinement/templates/ex-sandbox-gateway.service.j2:12`; nothing would have caught a second one.
- `Lagrange.Hosting.Reconcile.reconcile_sandboxes/1` (`reconcile.ex:51`), `stop_unclaimed/1` (`:75`) and `terminate_orphans/2` act on every listed sandbox no record claims. `ExSandbox.Sandbox` defaults `listed: true` (`deps/ex_sandbox/lib/ex_sandbox/sandbox.ex:123`). `LagrangeBrowser.BrowserSandbox` sets `listed: false` (`browser_sandbox.ex:389`). Hosting builds its sandboxes in `provision.ex:138`. `Lagrange.Hosting.Extension` (`extension.ex:35`) sets the Docker owner label per product.
- `Lagrange.Engine.StageLease.bulk_records/3` (`stage_lease.ex:100`) calls `Ash.bulk_update!` with `strategy: :atomic, return_records?: true` and no `return_errors?`. `StageLeases.guarded/2` logs "agents: stage lease ... skipped: ..." with whatever came back. No package under `packages/*/lib` passes `return_errors?: true`.
- `RunEvent`'s `create :emit` (`run_event.ex:357`) takes `:payload` as `:map` (`:221`). `Manifest.record/2` (`manifest.ex:127`) calls `Lagrange.Engine.record_manifest` and logs "could not record its manifest" when it raises. No engine code handles NUL.

- `TranscriptPane` reads the conversation in a `start_async` (`packages/lagrange_web_kit/lib/lagrange_web/shell/live/transcript_pane.ex:193`). `landed/3` (`:204-206`) lands the read and then calls the host's `tracked/1` (`:223-227`), which carries no events. `land/2` calls `follow_latest/2` (`:538`), which calls `RunFeed.follow(socket, run, history: read)` (`:544`).
- `RunFeed.start/3` (`run_feed.ex:96-111`) subscribes after the history's cursor and absorbs the catch-up events into `@feed`, but does not call `handle_feed/2`. `refollow/3` (`:83-94`) does, through `deliver/2` (`:151-157`). The live copies of the caught-up events are dropped by `Subscription.absorb/2` because `seq <= last_seq` (`packages/lagrange_engine/lib/lagrange/engine/port/subscription.ex:85`). So events written during the read reach the drawn feed and never the host.

## Goals / Non-Goals

**Goals:** every alert has a resolver at the moment it fires; a deploy that leaves the host logging errors or warnings does not read green; reconciliation cannot destroy another part's sandbox; a bulk failure's warning names its cause; a NUL byte costs one replacement character, not a row.

**Non-Goals:** traces after deploy; ex_sandbox's own default; NUL in columns other than run event payloads and manifests.

## Decisions

### D1. `resolves` on the alert, required at fire

`Alert` gains `resolves` (`:condition` or `:notice`, `allow_nil?: false`), accepted by `fire` and added to its `upsert_fields`. A notice sweep (an Oban cron worker in observability, reusing the existing operator-notification delivery record) resolves firing `:notice` alerts whose notification is delivered, through the existing `resolve` action, so `resolved_at` and `transition_key` behave as today. `OutageNotice.settle/1` is deleted once the sweep owns back notices. Alternative: a timeout per rule. Rejected: a notice is done when the operator has it, not after a guessed delay.

A source rule fails a `fire_alert!` call or a `fire` action call whose arguments carry no literal `resolves:`. The attribute alone already fails at runtime; the rule moves that failure to the gate.

### D2. A log read after cutover

After `host.status` passes, `mix host.deploy` reads the journal of the product's release unit and the platform's units (`ex-sandbox-gateway`, the gateway and the backup units the hosting record lists) from cutover to cutover plus the settle window, through `LagrangeHost.Logs`. A line counts when journald priority is warning or worse, or when it matches the Elixir logger's `[warning]` or `[error]` prefix. The product's accepted rows live in `ops/host_accepted_logs.tsv` with `unit`, `pattern` and `reason`; a row without a reason fails before the push. Exit 3 is reused so a caller that already treats it as "cut over, do not redeploy" needs no change.

### D2a. Sandboxes and alerts after cutover

At the end of the settle window, `mix host.deploy` asks the serving release one question through `LagrangeHost.host_command/2`, the way `host.status` reaches the host. The release answers three counts. The first two are what `Lagrange.Hosting.StrandedSandboxes.count/1` already counts (`stranded_sandboxes.ex:25`): records `failed` with a reason in `ColdStartWorker.host_causes/0`, and records `starting` for longer than `ApplicationLiveness.hold_ms/0`. The third is the number of firing operator alerts, read through the `Alert` resource. Any count above zero is a finding in the same exit 3 summary as the journal lines, each with its count and the command that lists the records or alerts. A tenant cause is not a finding, because a tenant over its own cap is not the host's fault. A host without the hosting extension reports the two sandbox counts as not read and checks the alerts alone.

Alternative: a fixed list of SQL queries run over ssh, as the operator ran them on 2026-11-04 and 11-05. Rejected, because the query would restate what `StrandedSandboxes` already decides and drift from it.

### D2b. Where the release's answer lives (decided 2026-11-06, task 4.3)

`lagrange_host` is `runtime: false` in a product, so no module of it is in the release, and no package below hosting can name both `StrandedSandboxes` and `Alert`. The question is therefore asked the way `probe-capabilities.sh` asks for capabilities: `priv/bin/host-health.sh` evaluates a short expression in the serving slot's node with `bin/<product> rpc`, on that slot's `slot-<x>.env` and as the serving account. The expression only composes what the packages already decide: `StrandedSandboxes.count/1` (host causes only, so a tenant cause never reaches `host.deploy`), `Lagrange.Observability.firing_alerts!/2` with an empty prefix, and `Lagrange.Platform.Application.extensions/0` to tell a release with no hosting extension, whose sandbox counts read `null` and print as not read. The answer is one JSON line; `LagrangeHost.Health.items/2` turns it into report items. With `failed`, `starting` or `alerts` the same script lists the records or alerts behind a count, and each failing item names that ssh command as its next step. A release that answers no JSON line fails the deploy after its cutover, since the counts were not read.

The script is graded by stubs (the slot `current` names, its node, the account, and that every question parses as Elixir); its run against a real release is task 4.4, held for a host. Alternative: a new `Lagrange.Extension` callback contributing health counts. Rejected for now: one consumer, and the expression adds no decision of its own.

### D3. Reconciliation sees only hosting's sandboxes

`Lagrange.Hosting.Provision` stays the only platform builder of a listed sandbox. The source rule fails any `%ExSandbox.Sandbox{}` literal or `ExSandbox.Sandbox.new/1` call outside `provision.ex` whose fields do not set `listed: false`. Reconcile additionally filters its listing by the product's owner stamp, which ex_sandbox's Docker driver already applies; S3 proves the filter rather than adding one. Flipping ex_sandbox's default to unlisted is upstream work and is out of scope.

### D4. Bulk calls ask for their errors

`StageLease.bulk_records/3` passes `return_errors?: true` and, on `%Ash.BulkResult{status: :error, errors: errors}`, returns `{:error, errors}` so `guarded/2` logs the first error's message. A source rule fails any `Ash.bulk_create`, `bulk_update` or `bulk_destroy` call in `packages/*/lib` whose options do not include `return_errors?: true`.

### D5. One NUL-replacing change on two actions

An Ash change, `Lagrange.Engine.Changes.ReplaceNul`, walks the listed map attributes and replaces `<<0>>` with U+FFFD in every binary key and value at any depth. `RunEvent.emit` and the stage action behind `record_manifest` both use it. The manifest digest is computed after the change so it matches what is stored. Alternative: escape NUL as `\u0000` text. Rejected: a reader would see an escape sequence it has to decode, and the digest would differ from the visible value anyway.

### D6. The catch-up goes through `deliver/2`

`RunFeed.start/3` hands the subscription's catch-up events to `deliver/2` after the feed is replayed from history, the way `refollow/3` already does, so `handle_feed/2` sees every event past the history once. History events stay out of `handle_feed/2`: the host derives them in `tracked/1` from what was read. `Subscription.absorb/2` keeps dropping the live copies, which is now correct because the host already has them. Alternative: pass the moved run to `tracked/1`. Rejected: every host would still re-read, which is the step this removes.

### D7. The run feed follows the chat studio (amended 2026-11-05)

`split-the-core-from-the-agent-studio` moves the chat studio, run feed included (its placement table, row one), from `lagrange_web_kit` into Axonn's repository at its task 3.1. `LagrangeWeb.Shell.Live.RunFeed`, `TranscriptPane` and their tests leave together by `ops/moved.tsv`. This change follows the move instead of racing it:

- Task 1.3 lands in Lagrange before split-the-core's task 3.1. The test `test/lagrange_web/shell/live/run_feed_catch_up_test.exs` then moves with `RunFeed` as a row of `ops/moved.tsv`, and `web-shell/FR-412` is one of the REMOVED deltas split-the-core's task 1.3 lists, since its only holding test leaves. Axonn's copy keeps the scenario ids in its test tags, so the behaviour stays graded in Axonn's tree.
- If split-the-core's task 3.1 lands first, task 1.3 cannot be done in Lagrange: the file it edits is gone. It becomes a change in Axonn's tree on the moved module, and `web-shell/FR-412` leaves this change. This change's `contract.yaml` is read-only, so that exit is a Spec Change Request a person answers; the agent writes the SCR and does not edit the contract.
- Either way, task 6.3 (Axonn drops its `tracked/1` re-read) waits for the catch-up to reach Axonn, through its pin in the first case and its own tree in the second.

Alternative: move FR-412 out of this change now and specify it in Axonn's repository. Rejected: the defect is in Lagrange today, the fix is one call, and the move has not started; landing it first costs nothing and keeps one history for the file.

### D8. Hosting parts follow the hosting decision point (amended 2026-11-05)

Tasks 2.1, 2.2, 3.1 and 5.3 edit `lagrange_hosting` (`OutageNotice`, `StrandedSandboxes`, `Reconcile`, the unlisted-sandbox rule over `BrowserSandbox`). `split-the-core-from-the-agent-studio` D7 keeps `lagrange_hosting` in Lagrange until 2027-02-05 or Reelsberry's sandbox decision, whichever is first, and then either keeps it or moves it whole into Axonn's repository. A task of this change still open when the move is decided goes with the package: it is re-filed as a change in Axonn's tree, with the requirement ids it verifies, and a person drops it here. `lagrange_host` (`mix host.deploy`, tasks 4.x), `lagrange_observability` (2.1's attribute) and `lagrange_engine` (1.1, 1.2, 5.1) stay in Lagrange either way. The source rule of 5.3 checks hosting's call sites; if the package leaves, the rule goes with it.

Decided 2026-11-05 (owner, 2026-11-05, on `split-the-core-from-the-agent-studio` D7): "develop in Lagrange". This change proceeds as written. If the decision point finds Reelsberry the only consumer, the package moves whole into Reelsberry's repository, and the open hosting tasks of this change are re-filed there in place of Axonn's.

### Enforcement

FR-012 by the `resolves` attribute's `allow_nil?: false` at runtime and the alert source rule in precommit; FR-221 and FR-223 by `mix host.deploy` itself; FR-001 by the reconcile tests and the unlisted-sandbox source rule; FR-549 by the bulk source rule; FR-550 by the change on both actions and a stream_data property test; web-shell/FR-412 by a RunFeed test whose run writes between the read and the subscription.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Alert` `resolve` action | Reused by the sweep; no second resolution path. |
| `OutageNotice.settle/1` | Deleted once the sweep resolves back notices. |
| Operator notification delivery record | Reused as the sweep's "delivered" signal. |
| `LagrangeHost.Logs` | Reused for the journal read. |
| `mix host.deploy` exit 3 | Reused for "cut over, logs not clean". |
| `RunFeed.deliver/2` | Reused by `start/3`; no new host callback. |
| `ops/lib/gates/source_rules/` | Extended with three rules on the existing rule shape. |
| ex_sandbox owner label | Reused as reconcile's product filter. |
| `Ash.bulk_update!` `return_errors?` | Reused; no wrapper module. |

## Risks / Trade-offs

- [A noisy unit makes every deploy exit 3] → That is the signal; the accepted-log row with a reason is the escape, and its reason is reviewed.
- [The alert source rule misses a call built from a variable keyword list] → The runtime `allow_nil?: false` still fails it on first fire, in tests.
- [U+FFFD loses the exact bytes of a transcript] → Accepted; NUL never renders and Postgres cannot store it in text.

## Migration Plan

Lands in Lagrange; `resolves` gets a migration that backfills `:condition` for existing rows and `:notice` for `site.back:` rules. Axonn and Reelsberry take it through `mix lagrange.upgrade`; any product `fire_alert!` call fails precommit until it declares. Rollback is a revert plus the down migration.
