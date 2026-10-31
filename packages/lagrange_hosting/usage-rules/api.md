# lagrange_hosting API

The hosting functions a product calls from its own code: its LiveViews,
controllers, Studio flows and operator tasks. Everything else in the package
is internal.

## `Lagrange.Hosting`

The sandbox lifecycle interface every caller uses.

- `Lagrange.Hosting.attach!/3`
- `Lagrange.Hosting.attachment!/2`
- `Lagrange.Hosting.deployment_topic/2`
- `Lagrange.Hosting.detach!/2`
- `Lagrange.Hosting.publish_estimate/0`
- `Lagrange.Hosting.record_sandbox!/3`
- `Lagrange.Hosting.record_start!/3`
- `Lagrange.Hosting.site_facts/1`
- `Lagrange.Hosting.site_facts/2`

## `Lagrange.Hosting.Actor`

The one seam the product calls `Lagrange.Hosting`'s actor-scoped resources through.

- `Lagrange.Hosting.Actor.fetch_project/2`
- `Lagrange.Hosting.Actor.for_tenant_id/1`
- `Lagrange.Hosting.Actor.person/1`

## `Lagrange.Hosting.AdvisoryLock`

Serializes a repair of one sandbox across every node, by the only lock the platform already shares: Postgres.

- `Lagrange.Hosting.AdvisoryLock.namespace/0`

## `Lagrange.Hosting.AiGateway`

The one door an application's model calls pass through: it resolves the application's `LAGRANGE_AI_TOKEN`, holds the application to its monthly cap before the provider is called, calls the provider through `Lagrange.ModelAccess.Api.Provider.Anthropic` with the platform's key, streams the reply back and records what the provider reported as the tenant's consumption as the `:api` backend.

- `Lagrange.Hosting.AiGateway.admit/1`
- `Lagrange.Hosting.AiGateway.cap_setting/0`
- `Lagrange.Hosting.AiGateway.chat/3`
- `Lagrange.Hosting.AiGateway.default_cap/0`
- `Lagrange.Hosting.AiGateway.embeddings/2`
- `Lagrange.Hosting.AiGateway.models/0`
- `Lagrange.Hosting.AiGateway.month_use/2`

## `Lagrange.Hosting.AiToken`

The per-project `LAGRANGE_AI_TOKEN` an application reaches the AI gateway with, bound to the project's `chat` install: removing the item revokes it.

- `Lagrange.Hosting.AiToken.gateway_url/0`

## `Lagrange.Hosting.ApplicationEnv`

Writes a project's application settings and secrets into a workspace as the file the application's start command sources.

- `Lagrange.Hosting.ApplicationEnv.default_in_use?/1`
- `Lagrange.Hosting.ApplicationEnv.env/1`
- `Lagrange.Hosting.ApplicationEnv.install/2`
- `Lagrange.Hosting.ApplicationEnv.install_for_environment/2`
- `Lagrange.Hosting.ApplicationEnv.values/1`

## `Lagrange.Hosting.ApplicationLiveness`

Whether a running sandbox's application answers on the address the edge dials, and starting it until it does.

- `Lagrange.Hosting.ApplicationLiveness.address/1`
- `Lagrange.Hosting.ApplicationLiveness.hold/1`

## `Lagrange.Hosting.ApplicationSetting`

One named, readable value a project's application reads at runtime, delivered beside its secrets by `Lagrange.Hosting.ApplicationEnv`.

- `Lagrange.Hosting.ApplicationSetting.history/1`

## `Lagrange.Hosting.Attachments`

The attachment interface `Lagrange.Hosting` exposes, each call but `occupant/2` keyed by the holder's reference.

- `Lagrange.Hosting.Attachments.expire_release_retry/1`

## `Lagrange.Hosting.Beam.Admission`

Admits a gateway on its own conformance run.

- `Lagrange.Hosting.Beam.Admission.register/1`

## `Lagrange.Hosting.Beam.GatewaySample`

One five-minute reading of a gateway's sandbox slice: `memory.current` against `memory.max`.

- `Lagrange.Hosting.Beam.GatewaySample.prune_cutoff/0`

## `Lagrange.Hosting.Beam.Placements`

Places BEAM sandboxes on gateways and records the starts that waited for capacity.

- `Lagrange.Hosting.Beam.Placements.admit/2`
- `Lagrange.Hosting.Beam.Placements.discharge/1`
- `Lagrange.Hosting.Beam.Placements.placed?/1`

## `Lagrange.Hosting.Beam.Remote`

The SSH link to a remote gateway.

- `Lagrange.Hosting.Beam.Remote.command/2`

## `Lagrange.Hosting.Beam.SandboxSample`

One reading of the memory a sandbox's scope used since the last reading, kept against its environment.

- `Lagrange.Hosting.Beam.SandboxSample.prune_cutoff/0`

## `Lagrange.Hosting.BootRecovery`

Brings back, at boot, every sandbox whose row says it is serving and whose compute is gone.

- `Lagrange.Hosting.BootRecovery.on_hello/1`

## `Lagrange.Hosting.CredentialProbe`

the product's implementation of `ExSandbox.Conformance.Credentials.Probe`.

- `Lagrange.Hosting.CredentialProbe.provision/1`
- `Lagrange.Hosting.CredentialProbe.teardown/1`

## `Lagrange.Hosting.Credentials`

The credential the sandbox already holds, handed to the application inside it.

- `Lagrange.Hosting.Credentials.secret_key_base/1`

## `Lagrange.Hosting.DataStore`

Creates, drops, and scopes a sandbox's own logical database.

- `Lagrange.Hosting.DataStore.extensions/0`
- `Lagrange.Hosting.DataStore.harden_platform_database/1`
- `Lagrange.Hosting.DataStore.missing_extensions/1`
- `Lagrange.Hosting.DataStore.placement/0`
- `Lagrange.Hosting.DataStore.platform_database_hardened?/1`

## `Lagrange.Hosting.Declaration`

An application's `lagrange.yaml`: the secrets, settings, hosts, next steps and webhooks it needs.

- `Lagrange.Hosting.Declaration.drop/3`
- `Lagrange.Hosting.Declaration.file_name/0`
- `Lagrange.Hosting.Declaration.merge/2`
- `Lagrange.Hosting.Declaration.parse/1`
- `Lagrange.Hosting.Declaration.reconcile/3`
- `Lagrange.Hosting.Declaration.reconcile_workspace/3`
- `Lagrange.Hosting.Declaration.render/1`

## `Lagrange.Hosting.Egress`

What a project's application may reach: the environment's defaults plus the project's `Lagrange.Hosting.NetworkGrant`s.

- `Lagrange.Hosting.Egress.enforced?/1`

## `Lagrange.Hosting.FullstackImage`

The container image a Docker-backed sandbox runs when the deployment names none, and the port its application listens on.

- `Lagrange.Hosting.FullstackImage.bake_digest/0`
- `Lagrange.Hosting.FullstackImage.bake_inputs/0`
- `Lagrange.Hosting.FullstackImage.build_image!/1`
- `Lagrange.Hosting.FullstackImage.root/0`

## `Lagrange.Hosting.FullstackImage.Builder`

Builds `Lagrange.Hosting.FullstackImage` at boot when it is absent.

- `Lagrange.Hosting.FullstackImage.Builder.run/1`

## `Lagrange.Hosting.GatewayBackend`

The state table for one environment: what its sandbox is doing, on what availability terms, and at what address.

- `Lagrange.Hosting.GatewayBackend.check_application/1`
- `Lagrange.Hosting.GatewayBackend.sandbox_report/1`

## `Lagrange.Hosting.HostPreconditions`

The boot check for host state the platform needs but never creates: it reads, and a precondition that fails is named with the Ansible role that declares it.

- `Lagrange.Hosting.HostPreconditions.failures/1`

## `Lagrange.Hosting.Hosts`

The hosts outside the platform a run's application needs.

- `Lagrange.Hosting.Hosts.blocked/1`
- `Lagrange.Hosting.Hosts.covers?/2`
- `Lagrange.Hosting.Hosts.limit_reached?/1`
- `Lagrange.Hosting.Hosts.output_reads/1`
- `Lagrange.Hosting.Hosts.revoke/3`
- `Lagrange.Hosting.Hosts.settle/2`

## `Lagrange.Hosting.ImageUser`

Compares the uid an image's container writes as against the uid the platform process runs as.

- `Lagrange.Hosting.ImageUser.agree/3`

## `Lagrange.Hosting.KnownHosts`

The hosts an application may be granted without asking the person: the APIs of well-known services, each on 443.

- `Lagrange.Hosting.KnownHosts.member?/2`

## `Lagrange.Hosting.Lifecycle`

Stopping and starting a provisioned sandbox.

- `Lagrange.Hosting.Lifecycle.memory_high/2`

## `Lagrange.Hosting.MaterializedApp`

Running the materialized application inside its sandbox, and reading whether it is currently building.

- `Lagrange.Hosting.MaterializedApp.boot_mark/0`
- `Lagrange.Hosting.MaterializedApp.building?/1`
- `Lagrange.Hosting.MaterializedApp.classify/1`
- `Lagrange.Hosting.MaterializedApp.compiling?/1`
- `Lagrange.Hosting.MaterializedApp.launcher/1`
- `Lagrange.Hosting.MaterializedApp.log_path/0`
- `Lagrange.Hosting.MaterializedApp.log_path/1`
- `Lagrange.Hosting.MaterializedApp.probe_script/2`
- `Lagrange.Hosting.MaterializedApp.progress/1`
- `Lagrange.Hosting.MaterializedApp.reading_script/1`
- `Lagrange.Hosting.MaterializedApp.slot_script/2`
- `Lagrange.Hosting.MaterializedApp.start/1`
- `Lagrange.Hosting.MaterializedApp.start_script/1`
- `Lagrange.Hosting.MaterializedApp.stop_script/1`

## `Lagrange.Hosting.MixCommand`

A sandbox mix task that skips mix's dependency check while the dependencies are unchanged since a full check passed, and a `mix deps.get` that keeps the compiled dependencies it did not change.

- `Lagrange.Hosting.MixCommand.command/2`

## `Lagrange.Hosting.OwnerCheck`

Filters `Lagrange.Hosting` rows to those whose `owner_ref` equals the actor's.

- `Lagrange.Hosting.OwnerCheck.isolates_on/0`

## `Lagrange.Hosting.PaymentWebhook`

Keeps one Stripe webhook endpoint at a project's production address and its signing secret in `STRIPE_WEBHOOK_SECRET`, and connects a pasted key to the account it belongs to.

- `Lagrange.Hosting.PaymentWebhook.address/1`
- `Lagrange.Hosting.PaymentWebhook.key/1`
- `Lagrange.Hosting.PaymentWebhook.key_name/0`
- `Lagrange.Hosting.PaymentWebhook.remove_endpoints/3`
- `Lagrange.Hosting.PaymentWebhook.unset_secret/3`
- `Lagrange.Hosting.PaymentWebhook.webhook_secret_name/0`

## `Lagrange.Hosting.ProvenVersion`

The last version a proof passed on, per environment.

- `Lagrange.Hosting.ProvenVersion.recorded/3`

## `Lagrange.Hosting.Provision`

Provisioning as a saga, so a failure anywhere leaves nothing behind.

- `Lagrange.Hosting.Provision.allowlist_refusal/1`

## `Lagrange.Hosting.Publish.Candidate`

The new version of a published application, built and started beside the one that serves.

- `Lagrange.Hosting.Publish.Candidate.seed_script/3`
- `Lagrange.Hosting.Publish.Candidate.slotted?/1`

## `Lagrange.Hosting.Publish.Estimate`

How long each publish phase usually takes, as the median over the platform's recent live deployments.

- `Lagrange.Hosting.Publish.Estimate.fixed/0`
- `Lagrange.Hosting.Publish.Estimate.medians/1`

## `Lagrange.Hosting.Publish.MigrationClassifier`

Categorises the top-level operations of what one migration applies going forward: its `up/0`, or its `change/0` when it has no `up/0`.

- `Lagrange.Hosting.Publish.MigrationClassifier.classify/1`

## `Lagrange.Hosting.Publish.Phases`

The work of the build, apply and smoke phases of a publish, each a function of the run map `Lagrange.Hosting.Workers.DeploymentWorker.deploy/3` threads through the walk, answering `{:ok, run}` or `{:error, {phase, output}}`.

- `Lagrange.Hosting.Publish.Phases.compiled/1`
- `Lagrange.Hosting.Publish.Phases.from_development/1`
- `Lagrange.Hosting.Publish.Phases.lock_check/2`
- `Lagrange.Hosting.Publish.Phases.started_sandbox/1`

## `Lagrange.Hosting.Publish.Plan`

What a publish is about to do, read before anything is admitted: the world the phases run in (`world/1`) and the plan over it (`plan/1`) -- the artifact to ship, reused when the source has not moved since the last build (`reusable_artifact/3`), and the migrations it carries.

- `Lagrange.Hosting.Publish.Plan.reusable_artifact/3`

## `Lagrange.Hosting.Publish.Steps`

The steps of a publish.

- `Lagrange.Hosting.Publish.Steps.bind/2`
- `Lagrange.Hosting.Publish.Steps.interrupted/2`
- `Lagrange.Hosting.Publish.Steps.load/1`
- `Lagrange.Hosting.Publish.Steps.phase/1`

## `Lagrange.Hosting.Publish.TierClassifier`

Plans the application tier for one deployment from the shape of its diff and the capability of its mechanism.

- `Lagrange.Hosting.Publish.TierClassifier.reloads_modules?/1`

## `Lagrange.Hosting.ReapStorage`

Makes the sandbox cluster's storage agree with the registry, in both directions.

- `Lagrange.Hosting.ReapStorage.grace_seconds/0`
- `Lagrange.Hosting.ReapStorage.inventory/0`
- `Lagrange.Hosting.ReapStorage.prune/1`
- `Lagrange.Hosting.ReapStorage.reap_storage/1`
- `Lagrange.Hosting.ReapStorage.reclaim?/0`
- `Lagrange.Hosting.ReapStorage.retention_days/0`
- `Lagrange.Hosting.ReapStorage.settled_count/1`

## `Lagrange.Hosting.Recompute`

Starts a sandbox, and recovers one opened without the service port its stack now publishes.

- `Lagrange.Hosting.Recompute.stale?/1`

## `Lagrange.Hosting.ReencryptCredentials`

Rewrites every `AshSandbox.EncryptedSecret` column from the previous key to the configured one.

- `Lagrange.Hosting.ReencryptCredentials.report/0`
- `Lagrange.Hosting.ReencryptCredentials.run/1`
- `Lagrange.Hosting.ReencryptCredentials.targets/0`

## `Lagrange.Hosting.RefusalCollector`

Turns `ex_sandbox`'s refusal telemetry into `Lagrange.Hosting.HostRequest` records.

- `Lagrange.Hosting.RefusalCollector.flush/0`
- `Lagrange.Hosting.RefusalCollector.start_link/1`

## `Lagrange.Hosting.Registry`

Resolves an environment's `target_stack` to a mechanism module.

- `Lagrange.Hosting.Registry.derive_stack/0`
- `Lagrange.Hosting.Registry.required_callbacks/0`

## `Lagrange.Hosting.ReservedAddress`

The literal addresses a grant is refused for beyond `ExSandbox.Egress.Allowlist`'s classes: shared address space (`100.64.0.0/10`, which holds a cloud's metadata endpoint), IETF protocol assignments (`192.0.0.0/24`), benchmarking (`198.18.0.0/15`), multicast, reserved and broadcast, and an IPv6 address that embeds an IPv4 one (NAT64 `64:ff9b::/96`, 6to4 `2002::/16`, mapped `::ffff:0:0/96`) the library or this module refuses.

- `Lagrange.Hosting.ReservedAddress.address/1`

## `Lagrange.Hosting.Restore`

Gives a holder's workspace back as it was at the start its attachment records, keeping the attempt: keeps the work under `refs/lagrange/attempts/<holder_ref>`, unwinds the migrations the holder added, reverts every non-person commit since the start in one platform commit, then restarts the preview so it serves the restored code.

- `Lagrange.Hosting.Restore.ref/1`
- `Lagrange.Hosting.Restore.restore/2`

## `Lagrange.Hosting.RestoreGaps`

What a restore left dangling, per tenant, changing nothing.

- `Lagrange.Hosting.RestoreGaps.lines/1`
- `Lagrange.Hosting.RestoreGaps.run/1`

## `Lagrange.Hosting.Routing.Address`

An environment's platform address: allocated once, then read.

- `Lagrange.Hosting.Routing.Address.allocate/2`
- `Lagrange.Hosting.Routing.Address.for_environments/2`

## `Lagrange.Hosting.Routing.Allocate`

Chooses the label a project holds.

- `Lagrange.Hosting.Routing.Allocate.candidates/2`
- `Lagrange.Hosting.Routing.Allocate.postfix_attempts/0`
- `Lagrange.Hosting.Routing.Allocate.tail/2`

## `Lagrange.Hosting.Routing.AuthorizationLedger`

Aggregates authorization decisions in memory and flushes them on a window.

- `Lagrange.Hosting.Routing.AuthorizationLedger.flush/1`
- `Lagrange.Hosting.Routing.AuthorizationLedger.flush_window_ms/0`
- `Lagrange.Hosting.Routing.AuthorizationLedger.reset/0`

## `Lagrange.Hosting.Routing.AuthorizationRecord`

The recorded outcome of a certificate authorization check.

- `Lagrange.Hosting.Routing.AuthorizationRecord.expired_count/1`
- `Lagrange.Hosting.Routing.AuthorizationRecord.prune_arguments/0`
- `Lagrange.Hosting.Routing.AuthorizationRecord.prune_cutoff/1`
- `Lagrange.Hosting.Routing.AuthorizationRecord.retention_days/0`

## `Lagrange.Hosting.Routing.CaddyClient`

Writes the platform's runtime routes to the edge proxy's admin API.

- `Lagrange.Hosting.Routing.CaddyClient.admin_socket/1`
- `Lagrange.Hosting.Routing.CaddyClient.admin_url/2`
- `Lagrange.Hosting.Routing.CaddyClient.crawler_path/0`
- `Lagrange.Hosting.Routing.CaddyClient.place/3`
- `Lagrange.Hosting.Routing.CaddyClient.route_config/4`
- `Lagrange.Hosting.Routing.CaddyClient.route_id/1`
- `Lagrange.Hosting.Routing.CaddyClient.route_set/1`

## `Lagrange.Hosting.Routing.CaddyMetrics`

Reads one counter, per hostname, out of Caddy's Prometheus exposition text.

- `Lagrange.Hosting.Routing.CaddyMetrics.host_label/0`
- `Lagrange.Hosting.Routing.CaddyMetrics.metric/0`
- `Lagrange.Hosting.Routing.CaddyMetrics.parse/2`

## `Lagrange.Hosting.Routing.CaddyReconciler`

Writes the platform's route set to the proxy: at boot, on a timer, and whenever a caller asks.

- `Lagrange.Hosting.Routing.CaddyReconciler.reconcile/1`
- `Lagrange.Hosting.Routing.CaddyReconciler.start_link/1`

## `Lagrange.Hosting.Routing.Changes.MintVerificationToken`

Mints the TXT challenge secret for a tenant-supplied hostname.

- `Lagrange.Hosting.Routing.Changes.MintVerificationToken.mint/0`

## `Lagrange.Hosting.Routing.Changes.NormalizeHostname`

Normalises a hostname to its canonical form, then validates it is DNS-valid.

- `Lagrange.Hosting.Routing.Changes.NormalizeHostname.reserved_labels/0`

## `Lagrange.Hosting.Routing.CrawlerFile`

The crawler file one environment's hostnames answer `/robots.txt` with.

- `Lagrange.Hosting.Routing.CrawlerFile.max_length/0`

## `Lagrange.Hosting.Routing.EdgePush`

Puts one environment's routes on the edge now, instead of at the reconciler's next pass.

- `Lagrange.Hosting.Routing.EdgePush.enabled?/0`

## `Lagrange.Hosting.Routing.Ensures`

What `Lagrange.Hosting.Routing.DomainRegistration`'s writes promise of the row they return.

- `Lagrange.Hosting.Routing.Ensures.attached?/2`
- `Lagrange.Hosting.Routing.Ensures.released?/2`
- `Lagrange.Hosting.Routing.Ensures.verified?/2`

## `Lagrange.Hosting.Routing.Label`

The label-to-hostname map, and the shape rule that makes it injective.

- `Lagrange.Hosting.Routing.Label.development_hex/1`
- `Lagrange.Hosting.Routing.Label.development_hex_length/0`
- `Lagrange.Hosting.Routing.Label.staging_qualifier/0`

## `Lagrange.Hosting.Routing.Origin`

Dynamic origin checking for long-lived connections.

- `Lagrange.Hosting.Routing.Origin.valid?/1`

## `Lagrange.Hosting.Routing.Pacing`

Bounds the rate of first-time certificate issuance.

- `Lagrange.Hosting.Routing.Pacing.confirm/1`
- `Lagrange.Hosting.Routing.Pacing.issued/1`
- `Lagrange.Hosting.Routing.Pacing.load_issued/0`
- `Lagrange.Hosting.Routing.Pacing.reset/0`
- `Lagrange.Hosting.Routing.Pacing.sweep/0`

## `Lagrange.Hosting.Routing.PostfixWords`

The curated postfix vocabulary the label walk draws on.

- `Lagrange.Hosting.Routing.PostfixWords.count/0`

## `Lagrange.Hosting.Routing.RouteSource`

The routes the edge proxy should be holding.

- `Lagrange.Hosting.Routing.RouteSource.routes/0`
- `Lagrange.Hosting.Routing.RouteSource.routes_for/1`
- `Lagrange.Hosting.Routing.RouteSource.upstream/1`

## `Lagrange.Hosting.Routing.Telemetry`

What routing emits, and why each event exists.

- `Lagrange.Hosting.Routing.Telemetry.classify_fault/1`
- `Lagrange.Hosting.Routing.Telemetry.events/0`
- `Lagrange.Hosting.Routing.Telemetry.issuance_failed/2`

## `Lagrange.Hosting.Routing.Verification`

One pending custom domain or email domain claim: whether it has proved control, its promotion and its expiry.

- `Lagrange.Hosting.Routing.Verification.attempt/1`
- `Lagrange.Hosting.Routing.Verification.events/0`
- `Lagrange.Hosting.Routing.Verification.expire/1`
- `Lagrange.Hosting.Routing.Verification.pending?/1`
- `Lagrange.Hosting.Routing.Verification.promote/1`
- `Lagrange.Hosting.Routing.Verification.proven?/1`

## `Lagrange.Hosting.Routing.Verify`

Observes whether an attached hostname is directed at this registration's own environment.

- `Lagrange.Hosting.Routing.Verify.challenge_name/1`
- `Lagrange.Hosting.Routing.Verify.deadline/1`
- `Lagrange.Hosting.Routing.Verify.expected_target/1`
- `Lagrange.Hosting.Routing.Verify.verification_window_hours/0`

## `Lagrange.Hosting.Sandboxes`

Releases the sandbox a detached attachment provisioned.

- `Lagrange.Hosting.Sandboxes.fail_next_releases/3`
- `Lagrange.Hosting.Sandboxes.running?/1`

## `Lagrange.Hosting.Schema`

What the platform does against the live database of a hosted application: running a named command in its sandbox, the migrations it holds, undoing exactly what one run applied, and the prebuilt dependency set a fresh workspace starts from.

- `Lagrange.Hosting.Schema.rollback/5`
- `Lagrange.Hosting.Schema.separate_versions/1`

## `Lagrange.Hosting.Script`

Runs one shell command in an application's sandbox, the one way the platform does: in `/workspace` with its credential when present, stdin closed, its output tailed and its JSON lines decoded.

- `Lagrange.Hosting.Script.lines/2`
- `Lagrange.Hosting.Script.tail/2`

## `Lagrange.Hosting.SiteFacts`

What an owner is shown about an environment's site: its sandbox's records of the last seven days, newest first, the share of that time it answered while meant to serve, and its memory peak of the last day against its reservation; the site's status derived from them; and each gateway's sandboxes for the operators.

- `Lagrange.Hosting.SiteFacts.uptime/2`

## `Lagrange.Hosting.StatusWatcher`

One process per environment per node, reading that environment's sandbox state and announcing it when it changes.

- `Lagrange.Hosting.StatusWatcher.subscribe/2`
- `Lagrange.Hosting.StatusWatcher.unsubscribe/1`
- `Lagrange.Hosting.StatusWatcher.whereis/1`

## `Lagrange.Hosting.StatusWatcher.Cadence`

How often a watched environment is re-read, as a function of the state it is in.

- `Lagrange.Hosting.StatusWatcher.Cadence.settled_ms/0`
- `Lagrange.Hosting.StatusWatcher.Cadence.transitional?/1`

## `Lagrange.Hosting.StoreSnapshot`

The ledger of tenant-store captures.

- `Lagrange.Hosting.StoreSnapshot.root/0`

## `Lagrange.Hosting.StoreSnapshots`

Capture, restore and retention of tenant stores, over the `Lagrange.Hosting.StoreSnapshot` ledger.

- `Lagrange.Hosting.StoreSnapshots.list/1`
- `Lagrange.Hosting.StoreSnapshots.restore/2`

## `Lagrange.Hosting.StripeConnect`

Stripe calls made for a person's own account: Connect OAuth, the account a key belongs to, and its webhook endpoints.

- `Lagrange.Hosting.StripeConnect.authorize_url/2`
- `Lagrange.Hosting.StripeConnect.configured?/0`
- `Lagrange.Hosting.StripeConnect.deauthorize/1`
- `Lagrange.Hosting.StripeConnect.exchange/1`

## `Lagrange.Hosting.Telemetry`

What sandbox emits, and why each event exists.

- `Lagrange.Hosting.Telemetry.events/0`
- `Lagrange.Hosting.Telemetry.preview_events/0`
- `Lagrange.Hosting.Telemetry.preview_reachability_changed/4`

## `Lagrange.Hosting.Workers.ColdStartWorker`

Starts one environment's sandbox because a request arrived for it (`openspec/questions/002-cold-start-ingress.md`).

- `Lagrange.Hosting.Workers.ColdStartWorker.host_causes/0`
- `Lagrange.Hosting.Workers.ColdStartWorker.host_failures/1`
- `Lagrange.Hosting.Workers.ColdStartWorker.relaunch_report/1`

## `Lagrange.Hosting.Workers.DeploymentWorker`

One publish, off the press that asked for it.

- `Lagrange.Hosting.Workers.DeploymentWorker.deploy/3`
- `Lagrange.Hosting.Workers.DeploymentWorker.job/5`

## `Lagrange.Hosting.Workers.GatewayHeartbeat`

Pings each remote gateway's launcher every 15 seconds.

- `Lagrange.Hosting.Workers.GatewayHeartbeat.beat/1`

## `Lagrange.Hosting.Workers.IdleSandboxSweepWorker`

Stops running `:on_demand` sandboxes that have served no request for their environment's `idle_timeout_seconds`.

- `Lagrange.Hosting.Workers.IdleSandboxSweepWorker.enabled?/0`
- `Lagrange.Hosting.Workers.IdleSandboxSweepWorker.idle_sandbox_ids/0`

## `Lagrange.Hosting.Workers.NotifyRunFailureWorker`

Mails the people who asked to be told that a run failed.

- `Lagrange.Hosting.Workers.NotifyRunFailureWorker.notify/1`

## `Lagrange.Hosting.Workers.ReleaseSweep`

Releases the sandboxes of detached attachments: a sandbox the holder provisioned is released, one it found running is left, and a failing release backs off until `release_attempt_limit/0` attempts, then waits for an operator with its reason kept.

- `Lagrange.Hosting.Workers.ReleaseSweep.due_holder_refs/0`
- `Lagrange.Hosting.Workers.ReleaseSweep.release_attempt_limit/0`
- `Lagrange.Hosting.Workers.ReleaseSweep.release_retry_at/2`

## `Lagrange.Hosting.Workers.SampleGateways`

Every five minutes, records each reachable gateway's sandbox-slice memory and each running sandbox's peak, and prunes readings older than 15 days.

- `Lagrange.Hosting.Workers.SampleGateways.sample/1`
