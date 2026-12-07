## Context

`keep-the-core-compact` decided what the core holds and where each
package goes. This audit reads the same tree for behaviour under
stress: isolation, failure, upgrade, rotation, scale, outage and
restore. It uses the gates already measured (the `ops/layers.exs`
graph, Boundary, `ops/baselines/compile_connected.tsv`, `api.snapshot`,
`surface.baseline`, the ceilings, the run metrics of ADR 0015) and adds
only what none of them computes.

Every row cites a path and line, a command and its output, or a commit
range. Counts are taken at b6d648100 with `git grep`, awk and Erlang
`xref` over `_build/dev`. "Inferred" marks a claim reasoned from the code
and not run.

## Goals / Non-Goals

Goals: a verdict per scenario, a STRIDE row per threat class, a drift
row per ADR, the missing metrics, findings ranked by harm to the people
using products, and a named follow-up for each fix.

Non-Goals: changing code, running load or chaos tests, re-deciding
anything `keep-the-core-compact` decided.

## Decisions

### D1. Quality-attribute scenarios

| # | Stimulus | Environment | Response measure | What the code does | Verdict |
|---|---|---|---|---|---|
| S1 | A request or subscription names another tenant's data, file, job, cache entry or topic | normal operation | nothing of the other tenant is read or received | Data: attribute multitenancy and policies (ADR 0003), `TenantIsolation` tests in 5 test files. Files: keys derived as `<tenant_id>/assets/<asset_id>`, never supplied, unsafe segments refused (`packages/lagrange_storage/lib/lagrange/storage/objects.ex:1-40, 75-101`). Cache: `PeriodSums` one entry per tenant (`period_sums.ex:72-77`). Topics: `"run:#{run_id}"` with no tenant (`packages/lagrange_engine/lib/lagrange/engine/events.ex:21`); public `join/1` subscribes to any string (`lagrange_engine/lib/lagrange/engine/events.ex:47-50`), and the moduledoc says a bare uuid "would receive any tenant's live events" (`lagrange/engine/events.ex:30`). 932 `authorize?: false` in `lib`, no ceiling | partial |
| S2 | One extension crashes in a loop, or grows its heap | production | the platform and the other extensions keep serving | One `:one_for_one` tree with the default intensity, 3 restarts in 5 s (`lagrange@206a8e8fa9:packages/lagrange_kernel/lib/lagrange/platform.ex:37`); a crash loop escalates and stops the repo, PubSub and Oban (inferred from OTP defaults). `keep-the-core-compact` 1.8 decided a supervisor per extension but not its intensity. No `max_heap_size` outside gatehouse (`gatehouse/capped.ex:54`) | missing |
| S3 | A node is lost mid-request or mid-job | two hosts, one fails | work resumes within a minute | Engine stages: database leases, 90 s lease, 30 s renew, the sweep resumes a lapsed one (`stage_leases.ex:1-24`, `stage_runner.ex:27-42`). Other Oban jobs: `Lifeline rescue_after: :timer.hours(2)` (`lagrange@206a8e8fa9:packages/lagrange_kernel/lib/lagrange/platform.ex:87`), so a password-reset mail (`password_reset.ex:11`, queue `identity_mail`) waits up to two hours. Distribution is off (`RELEASE_DISTRIBUTION=none`, `materialized_app.ex:307`), so `:global` locks at `model_access/cli.ex:215-221`, `hosting/script.ex:72`, `lagrange_browser/browser_sandbox.ex:312` hold on one node only, and PubSub does not cross nodes (inferred) | partial |
| S4 | A release deploys while the old one still serves | rolling deploy | no request fails on the schema | `mix lagrange.migrations.check` refuses a drop, rename, type change, unreadable `execute` or non-concurrent index unless `@contraction true` (`packages/lagrange_kernel/lib/mix/tasks/lagrange.migrations.check.ex`, gate step at `ops/lib/gates.ex:844-852`). `Platform.Drain` pauses Oban for a sibling from `Node.list/0` (`platform_drain.ex:1-60`); with distribution off there is no sibling and it resumes at once (inferred) | holds |
| S5 | A release or a migration is rolled back | after a bad deploy | the previous release serves on the schema it knows | 236 of 242 migrations define `down`; 13 are contractions; drops in engine `20261025062336`, `20261026140000`, kernel `20260815181721`, `20260821150000`, `20260902040729`, model_access `20260902040730` raise on `down`. `Release.rollback/2` (`platform_release.ex:156-171`); `mix host.rollback` reaches only the release before last (`host.deploy.ex:21`) | partial |
| S6 | A signing or encryption secret leaks and is rotated | production | no user is logged out and no stored secret is lost | One `token_signing_secret` with no key ring (`packages/lagrange_kernel/lib/lagrange/secrets.ex`): rotation signs out every user (inferred). TOTP: "Rotating that secret makes every stored secret unreadable, and every operator re-enrolls" (`operators/totp.ex:9-13`). De-identification key "is not rotatable in place" (`metering/changes/deidentify_tenant_records.ex:16`). Three at-rest mechanisms: `Plug.Crypto.MessageEncryptor` (TOTP), `AshSandbox.EncryptedSecret` (hosting, model_access) and `Lagrange.Resource.Secrets.Encrypted` (resource, kernel), with two re-encryptors: `Lagrange.Resource.Secrets.Reencrypt` (tested, `secrets_reencrypt_test.exs`) and `Lagrange.Hosting.ReencryptCredentials` (no test names it). `ModelAccess.Credential.secret` is an `AshSandbox.EncryptedSecret` (`model_access/credential.ex:86`), so its rotation lives in hosting. Webhook endpoint secrets rotate (`webhooks/changes/rotate_secret.ex`); tenant database roles rotate (`data_store.ex:289`) | partial |
| S7 | 500 tenant databases on one cluster | managed tier | each tenant app connects and runs jobs | Preflight refuses more than `(max_connections − reserved) / pool_size` sandboxes: `(180 − 10) / 2 = 85` (`sandbox_databases/tasks/preflight.yml:12-21`, `host_context/defaults/main.yml:40`); default ceiling 64 (`sandbox_databases/defaults/main.yml:13`). pgbouncer `pool_mode = transaction` (`pgbouncer.ini.j2:17`) with no `prepare: :unnamed` or `max_prepared_statements` anywhere, so named prepared statements may fail (inferred, pgbouncer version unchecked). One platform Oban with `FairEngine`; PubSub node-local | missing |
| S8 | Stripe, a model vendor, the object store or mail is down | production | the person gets a fast, named failure and queued work resumes | `Lagrange.Http`: no retry, 15 s receive, 5 s connect, capped body, named failure kinds (`packages/lagrange_kernel/lib/lagrange/http.ex:1-25`). Payments copies the same defaults (`lagrange@206a8e8fa9:packages/lagrange_payments/lib/lagrange_payments/http.ex:20-25`). Anthropic retries only before the stream begins (`api/provider/anthropic.ex:36-48`). Object store: 15 s, retries safe methods (`objects.ex:823-842`). Mail: Oban, up to 160 attempts (`accounts/identity_mail.ex:39`). No circuit breaker in `mix.lock`: during an outage each request still waits up to 15 s | partial |
| S9 | One tenant asks for its data back after a loss | production | that tenant alone is restored | Platform plane: `Tenancy.Export` writes JSONL, objects and a manifest, leaves sensitive attributes out, link 24 h, archive 7 days (`tenancy/export.ex:1-16`); no import. Tenant app plane: `DataStore.capture/restore`, one transaction (`data_store.ex:318-320`, `data_store/dump.ex`). Host backups dump whole clusters (`lagrange_pg_dump_*` in `roles/databases/defaults/main.yml`) | partial |

### D2. STRIDE on the tenant boundary

| Threat | Where | Finding | Verdict |
|---|---|---|---|
| Spoofing | inbound webhooks | Standard Webhooks HMAC-SHA256, 300 s tolerance, `secure_compare` (`webhooks/signature.ex`); Stripe v1 HMAC, 300 s, constant time (`lagrange_payments/webhook.ex`); Telegram secret header (`telegram/updates.ex:21-30`); Gemini and OpenAI `verify_webhook` return `{:error, :unverified}` (`lagrange_media/providers/gemini.ex:71`, `lagrange_media/providers/openai.ex:87`) | holds |
| Spoofing | operators | passkeys, TOTP, step-up (`step_up.ex:89`) | holds |
| Tampering | object keys, migrations | keys derived, never supplied (S1); expand and contract gated (S4) | holds |
| Repudiation | admin console | operator acts audited (`ItemAction` to `Operators.Changes.Audit`); `AuditLive` is cross-tenant and "reading it leaves no audit entry" (`audit_live.ex:5`); Atlas records reads (`stage_context.ex:25`) | partial |
| Information disclosure | PubSub | topics carry no tenant (S1); `Events.join/1` is public and its caller passes a resource notification topic (`lagrange_web/run_feed.ex:121-131`); the `pubsub_check` gate checks only that subscriptions sit in live views (`resource/pubsub/check.ex`, platform/FR-120) | partial |
| Information disclosure | logs and telemetry | outside calls redacted (`http/redact.ex`, platform/FR-285); CLI failure tails redacted (`model_access/cli/redact.ex`); trace spans scrubbed before export (`tracing/egress.ex:141-151`); Ash `sensitive?` attributes redacted on inspect. `Logger` calls with `inspect(reason)` are not gated (inferred low risk) | holds |
| Information disclosure | export | sensitive attributes left out; link expires (S9) | holds |
| Denial of service | outside calls, pools, memory | no breaker (S8); connection ceilings refuse rather than queue (S7); no heap bound (S2); Hammer rate limiting present in `mix.lock` | partial |
| Elevation of privilege | ambient authority | `authorize?: false` in `lib`: hosting 296, engine 249, kernel 193, billing 84, observability 39, model_access 31, resource 12, app 12, storage 6, gen 4, web_kit 3, admin_kit 3; no file in `ops/baselines/` counts them | partial |
| Elevation of privilege | sandbox egress | browser sandbox has no network interface, `:egress` an optional proxy (`lagrange_browser/browser_sandbox.ex:177-210`); CLI launches "No proxy, no launch" (`cli/egress.ex:43-68`); tenant apps `--network none` plus grants (`fullstack_image.ex:9`, `hosting/declaration.ex:199`); unmet guarantees reported (`Cli.Launch.unmet_guarantees/0`) | holds |
| Dependencies | advisories | `mix deps.audit`: "No vulnerabilities found." `mix hex.audit`: "No retired or security advisory packages found" (both run 2026-11-23 at b6d648100) | holds |

### D3. Runtime architecture

- Supervision. `Lagrange.Platform` starts the repo, PubSub, a task
  supervisor, Oban (paused by Drain), the pool check, every extension's
  children, Drain, the AshAuthentication supervisor and the waiting-jobs
  check, all `:one_for_one` (`platform.ex:37, 97-124`). The engine runs
  its own tree with a second PubSub, `Lagrange.Engine.PubSub`, two ETS
  caches and local registries (`engine/supervisor.ex:15-28`).
- Oban. One instance; queues and crontab gathered from extensions;
  Pruner 3 days, Lifeline 2 hours, Cron (`lagrange@206a8e8fa9:packages/lagrange_kernel/lib/lagrange/platform.ex:81` to `:91`). The engine
  replaces Lifeline for stages with leases; nothing does for the rest.
- Clustering. No libcluster, dns_cluster or horde in `mix.lock`;
  distribution is off. Four `:global` lock sites therefore lock one node.
  Either distribution is wanted and missing, or the locks should be
  database locks (operator decision 1.6).
- Back-pressure and timeouts. Bounded bodies and timeouts on every
  outside call read (S8); stage concurrency 4 per node
  (`stage_runner.ex:27-42`); no breaker.
- Hot `persistent_term` writes. `Tracing.Egress.record/1` puts
  `@last_export` on every successful export batch
  (`tracing/egress.ex:163-166`); `RollupReporter` puts on every funnel
  flush (`rollup_reporter.ex:230`). Each put of a new value scans every
  process (inferred cost; not measured).
- Observability. Run metrics (ADR 0015), redacted exchange log, trace
  egress with a failing flag. The two-hour rescue and supervisor
  escalations emit no event of their own (inferred).

### D4. ADR drift

| ADR | Decision | Tree | Status |
|---|---|---|---|
| 0001 | synchronous, bounded stage dispatch | reversed: the job starts the stage and detaches (`stage_runner.ex:2-3`, `await_ms: 0` at `:42`); no ADR or requirement records it (task 2.4) | drift |
| 0003 | two planes; attribute multitenancy on the platform | holds for data and files; PubSub topics sit outside both planes (S1) | partial |
| 0007 | configured data over coded engine | tooling holds its configuration in code: `ops/lib/gates.ex` is 1,002 lines of step tables | partial, inferred |
| 0008 | ports only at a seam with a second implementation | the object store has no behaviour and one implementation; tests inject a transport (`objects.ex:820-822`) | holds |
| 0010 | hosting is the app builder's capability | hosting sits in `framework`; decided by `keep-the-core-compact` 1.10 and 1.3; the ADR text is not amended | known, decided |
| 0011 | CLI or API backends, confined | `Cli.Egress.confine/2` fails closed | holds |
| 0014 | verification derived; fitness functions | no fitness function covers `authorize?: false`, supervisor intensity, the rescue window or topic scoping | partial |
| 0015 | run metrics | present | holds |
| 0004 | adapter allowlist | the adapter and its test are gone; the engine takes no dependency on model access, so the layer gate holds the direction | holds by structure |
| 0012 | lowest tier by consumers; three uses | `capability: []`, directions enforced by `ops/layers.exs` | holds |
| 0013 | incubating packages | enforced (`platform/FR-255`), unused here; the header still says proposed | holds |

### D5. Metrics no gate computes

Martin's metrics per package, from runtime `in_umbrella` or path deps in
each `mix.exs` (`only: :test` left out). Ca incoming, Ce outgoing,
I = Ce/(Ca+Ce), A = files with `@callback` or `defprotocol` over
modules, D = |A + I − 1|. Spark DSL extensions are abstractions this
count misses, so A is a floor.

| package | Ca | Ce | modules | I | A | D |
|---|---|---|---|---|---|---|
| resource | 12 | 0 | 95 | 0.00 | 0.06 | 0.94 |
| kernel | 8 | 2 | 354 | 0.20 | 0.03 | 0.77 |
| storage | 8 | 2 | 37 | 0.20 | 0.00 | 0.80 |
| billing | 8 | 3 | 44 | 0.27 | 0.00 | 0.73 |
| engine | 6 | 3 | 427 | 0.33 | 0.06 | 0.61 |
| model_access | 2 | 5 | 76 | 0.71 | 0.08 | 0.21 |
| observability | 2 | 5 | 46 | 0.71 | 0.00 | 0.29 |
| web_kit | 1 | 6 | 98 | 0.86 | 0.01 | 0.13 |
| hosting | 0 | 10 | 202 | 1.00 | 0.03 | 0.03 |
| admin_kit | 0 | 8 | 120 | 1.00 | 0.04 | 0.04 |
| loop | 0 | 3 | 121 | 1.00 | 0.02 | 0.02 |
| gatehouse | 2 | 0 | 290 | 0.00 | 0.03 | 0.97 |

The core sits in the zone of pain: stable and concrete. That is
acceptable for data types (resource) and a problem where a second
implementation is likely: storage and billing have no behaviour at all.

Module cycles, from `xref` strong components over `ME || AM` on each
package's `ebin`. Ash domains and their resources name each other, so
part of every count is inherent.

| package | modules | cyclic components | sizes |
|---|---|---|---|
| resource | 122 | 0 | |
| storage | 44 | 3 | 6, 2, 2 |
| billing | 56 | 1 | 7 |
| kernel | 426 | 11 | 3 ×4, 2 ×7 |
| hosting | 237 | 3 | 35, 4, 3 |
| engine | 554 | 1 | 107 |

The engine's component spans `Roles` 15, `Profiles` 9, `Evals` 6,
`Flow` 5, `Prompt` 4, `Executor` 4, `Walls` 3, `Port` 3. Its `lib` is
53,990 lines under `lagrange/engine/`: roles 5,424, flow 3,706, evals
2,882, changes 2,706, pipeline 2,433, run 2,354, profiles 2,174, prompt
2,008, workers 1,223, port 995, atlas 966, executor 943.

Change coupling over 90 days (`git log --since=90.days --no-merges
--name-only -- packages`, commits touching a `lib`): 2,062 commits; 1,732
(84%) touch one package. Most co-changed pairs: gatehouse with
gatehouse_openspec 36, engine with kernel 27, hosting with kernel 25,
engine with model_access 25, kernel with web_kit 24, kernel with test_kit
24. Engine and kernel co-change 27 times though the engine reaches the
kernel at runtime only through billing (`lagrange_engine/mix.exs:88`):
a coupling the layer graph does not show.

### D6. Tooling as architecture

`packages/lagrange_loop/lib/lagrange/loop/runner.ex` is 3,533 lines, 6
public and 224 private functions. In 90 days its commit messages cite 74
distinct requirement ids, 79 of them in `coding-loop`. Every new loop
behaviour lands as private functions in one module: one module with one
reason to change per requirement. The split that stops the churn follows
the run's phases, each a module the runner calls: admission, the coder
turn, the gate run, the hand-back, the landing and the stall handling.

`packages/gatehouse/lib/gatehouse/gates.ex` is 1,799 lines, 39 public
functions. It holds the step scheduler (`run/2`, `waits/1`), the pass
ledger (`record_pass/2`, `passed?/3`, `ledger/2`, `tree_hash/1`), the
report (`summary/1`, `report/2`), the fix plan (`fix_plan/1`, `fix/2`,
`apply_fixes/2`), the gate environment (`gate_env/2`, `in_gate_env/4`)
and the script runner (`script!/3`). Its commits cite 58 requirement
ids, 37 in `testing`. The split is one module per concern, with
`run/2` as the only entry the others need. The step tables in
`ops/lib/gates.ex` are configuration living in code (ADR 0007).

### D7. Ranked findings

Ranked by harm to the people using products, then by cost to the
developers.

1. Secrets cannot be rotated without harm (S6). A leaked
   `token_signing_secret` forces a choice between exposure and signing
   out every user and every operator's TOTP. Three at-rest encryption
   mechanisms and two re-encryptors duplicate one job; model credentials
   rotate only through hosting.
2. Ambient authority on the tenant boundary (S1, D2). 932
   `authorize?: false` with no ceiling; a public `Events.join/1` and
   topics with no tenant. One wrong call site leaks another tenant's
   events.
3. Jobs on a lost node wait two hours (S3). Identity mail
   (`password_reset.ex:11`), messenger delivery and metering writes rely
   on `Lifeline rescue_after: :timer.hours(2)` (`lagrange@206a8e8fa9:packages/lagrange_kernel/lib/lagrange/platform.ex:87`);
   only engine stages have leases.
4. One extension can stop the platform (S2). Default intensity on the
   platform tree and no heap bound. The decided per-extension supervisor
   needs its own intensity, no escalation and a heap limit.
5. No restore of one tenant's platform data (S9). Export is one way and
   leaves sensitive fields out; host backups are whole clusters.
6. The tenant-database ceiling is 85 per cluster (S7), and transaction
   pooling has no prepared-statement handling (inferred).
7. Outages are slow, not fast (S8). No breaker, so each request waits up
   to 15 s; payments copies `Lagrange.Http`'s defaults, and six other
   paths call Req or Finch directly (`lagrange_ai/gateway.ex:42,67`,
   `hosting/probe.ex:175,262`, `routing/caddy_client.ex:335`,
   `anthropic.ex:50`, `lagrange_site/fetch.ex:209`, `objects.ex:823`).
8. Locks and events assume a cluster that does not exist (D3).
   `:global` locks and PubSub act on one node with distribution off.
9. Developer cost in the engine: one 107-module cycle across roles,
   profiles, evals and flow (D5), and a hidden engine–kernel coupling.
10. Tooling churn (D6): runner.ex and gates.ex absorb every new
    requirement.
11. `persistent_term` writes on every trace export and funnel flush (D3,
    inferred cost).
12. A bad release rolls back one step at most (S5). `mix host.rollback`
    reaches only the release before last, and six contractions raise on
    `down`.
13. No failure scenario has been exercised. Every verdict of D1 is read
    from code (Risks), and none is drilled.

### D8. Follow-up changes

| Finding | Follow-up change |
|---|---|
| 1 | `rotate-every-secret-on-a-key-ring`: a key ring for token signing, TOTP and de-identification; one encrypted-secret type and one re-encryptor in resource |
| 2 | `scope-every-topic-to-a-tenant`: tenant in every topic, `Events.join/1` internal, `pubsub_check` checks scoping |
| 2 | `cap-the-unauthorized-calls`: a falling ceiling on `authorize?: false` per package |
| 3 | `rescue-a-lost-job-in-minutes`: ten minutes on every queue, longer work split into stages (decision 1.3) |
| 4 | added to `keep-the-core-compact` 4.1: intensity, no escalation and `max_heap_size` per extension |
| 5 | `restore-one-tenant`: import of the export, sensitive attributes encrypted for the tenant (decision 1.4) |
| 6 | `size-the-tenant-database-cluster`: 500 per cluster, the means chosen after check 2.2 (decision 1.2) |
| 7 | `fail-fast-on-an-outside-outage`: `Lagrange.Http` moves to a new `library` package, `lagrange_http`, every package uses it, with a breaker per host (decision 1.5) |
| 8 | `lock-through-the-database`: the four `:global` locks become Postgres advisory locks; distribution stays off (decision 1.6) |
| 9 | `break-the-engine-cycle`: after check 2.3 |
| 10 | `split-the-loop-runner` and `split-the-gate-runner` |
| 11 | `keep-hot-paths-off-persistent-term` |
| D2 | `audit-the-audit-reader`: reading `AuditLive` leaves an audit entry (decision 1.7) |
| 12 | `roll-back-any-recent-release`: several releases kept; an irreversible contraction ships in its own release after its expansion has served (decision 1.8) |
| 13 | `drill-the-failure-scenarios`: recurring staging drills for a lost node, a silent provider, one tenant's restore and a key rotation (decision 1.9) |

### Reuse record

- The scheduler, ledger and report splits of D6 reuse gatehouse's
  existing module boundaries (`Gatehouse.Gates.{Cheap, Overload, Yield}`).
- The key ring reuses `Lagrange.Resource.Secrets.Key` and
  `Secrets.Reencrypt`, the tested mechanism; hosting's
  `ReencryptCredentials` and the TOTP `MessageEncryptor` fold into it.
- The topic check extends `Lagrange.Resource.PubSub.Check`; no new gate.
- The ceiling on `authorize?: false` follows the existing
  `ops/baselines/*.ceiling` files.

## Risks / Trade-offs

- Verdicts read from code can be wrong where configuration overrides a
  default at deploy time (Lifeline, intensity, pool sizes). Check 2.1
  reads the deployed values.
- The cycle counts include inherent Ash domain cycles; check 2.3 removes
  them before a split is drafted.
- A key ring adds a configuration step for every product; without it a
  rotation logs everyone out.

## Migration Plan

None. The follow-ups carry their own.
