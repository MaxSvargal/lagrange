# Hosting behaviour with no requirement

Task 3.2 of `specify-the-core-before-more-tooling`, read on 2026-11-05 from
`lagrange_hosting`'s public and extension modules (`@moduledoc tier:`). A
module is listed when its source cites no requirement the `hosting` or
`hosting-routing` spec, or an open change's delta for either, holds. The
method is the one `engine.md` states.

The `hosting` spec holds ten requirements under the `sandbox/` and
`agents/` prefixes, all about builds and starts. Most listed modules cite
other `sandbox/FR-…` ids that no spec holds: they were retired when hosting
moved into the framework, and the code kept their names.

## Groups, in the order to specify them

Each group lands as its own small change with residue only (design D3).
The order follows the product rule: data loss first, then security, then
what a tenant sees.

1. **What a restore trusts**: a capture is restorable only once complete
   with its size and digest, a restore checks the file before it writes,
   retention keeps the newest captures per environment, and a publish
   migrates only after its snapshot completed. `StoreSnapshot` (and
   `StoreSnapshots`, which carries no tier), the snapshot gate in
   `Workers.DeploymentWorker`. Opened as `specify-what-a-restore-trusts`.
2. **Dropping a store nobody claims**: the grace period, the five
   conditions, the retry-safe destroy. `ReapStorage`, `OrphanedStore`,
   `Destroy`, `DataStore`, `DataStore.Connection`, `Reconcile`.
3. **What a publish runs against a customer's store**: withheld
   contractions, the migration classifier, proven versions.
   `Publish.MigrationClassifier`, `PendingContraction`, `Publish.Steps`,
   `Publish.Prover`, `Publish.Walker`, `ProvenVersion`, `Artifact`,
   `FullstackImage`.
4. **Secrets and settings**: `Credentials`, `ReencryptCredentials`,
   `ApplicationSecret`, `Workers.InstallApplicationSecretsWorker`,
   `ApplicationEnv`, `ApplicationSetting`, `ApplicationSettingChange`.
5. **Custom domains**: `Routing.DomainRegistration`, `Routing.Verify`,
   `Routing.Verification`, `Routing.AuthorizationLedger`,
   `Routing.AuthorizationRecord`, `Routing.Label`, `Routing.ProjectLabel`,
   `Routing.Address`, `Routing.Changes.NormalizeHostname`,
   `Routing.IssuedHostname`.
6. **Egress**: `NetworkGrant`, `Egress`, `Workers.ApplyEgressWorker`,
   `KnownHosts`.
7. **Payments of a hosted application**: `PaymentWebhook`,
   `PaymentConnection`, `StripeConnect`, `Workers.RegisterPaymentWebhook`.
8. **Edge configuration**: `Routing.CaddyClient`, `Routing.CaddyReconciler`,
   `Routing.EdgePush`, `Routing.RouteSource`, `Routing.Derive`,
   `Routing.Targets`, `RoutingTargets`, `Routing.HostResolution`,
   `Routing.Origin`, `Routing.CrawlerFile`, `Routing.Pacing`.
9. **Placement, capacity and restarts**: `Beam.*`, `Slots`,
   `Workers.AwaitCapacity`, `Workers.SampleGateways`,
   `Workers.GatewayHeartbeat`, `Workers.RestartSandbox`,
   `Workers.RestartApplication`, `Workers.StartApplication`,
   `Workers.IdleSandboxSweepWorker`, `Workers.ReleaseSweep`,
   `StatusWatcher`.
10. **Notices to a tenant**: `Workers.NotifyEnvironmentStoppedWorker`,
    `Senders.SendEnvironmentStoppedEmail`, `Workers.NotifyRunFailureWorker`,
    `NextStepOffer`.
11. **The rest**, to sort when the groups above land: `AiGateway` and
    `AiToken` (cite `metering` and `model-access`), `Declaration`,
    `Schema`, `Extension`, `Product`, `Installation`, `Registry`, `Hosts`,
    `Script`, `Restore`, `RestoreGaps`, `Telemetry`, `Actor`, `Project`,
    `Environment`, `Sandboxes`, `SandboxRecord`, `HostRequest`,
    `Attachment`, `TenantLifecycle`, `Workers.RequestActivityScrapeWorker`.

## Drift found on the way

- `store_snapshots_test.exs` names `sandbox/FR-227/S1` and
  `sandbox/FR-228/S1` in a `describe`; no spec holds either.

## Modules

Read 175 modules; 104 public or extension; 90 cite none, 15646 lines.

### lagrange/hosting

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Hosting.DataStore` | public | 605 | 15 | - | sandbox/FR-247 |
| `Lagrange.Hosting.StatusWatcher` | public | 548 | 20 | - | studio/FR-008 |
| `Lagrange.Hosting.Declaration` | public | 483 | 7 | - | sandbox/FR-241, sandbox/FR-246 |
| `Lagrange.Hosting.ReapStorage` | public | 437 | 8 | deployment/FR-092 | - |
| `Lagrange.Hosting.Credentials` | public | 325 | 13 | deployment/FR-121 | sandbox/FR-289 |
| `Lagrange.Hosting.ApplicationSecret` | public | 321 | 2 | - | sandbox/FR-108, sandbox/FR-232 |
| `Lagrange.Hosting.OrphanedStore` | public | 304 | 1 | - | - |
| `Lagrange.Hosting.StoreSnapshot` | public | 301 | 5 | - | sandbox/FR-228, sandbox/FR-230 |
| `Lagrange.Hosting.AiGateway` | public | 297 | 9 | metering/FR-028, model-access/FR-052 | - |
| `Lagrange.Hosting.HostRequest` | public | 287 | 1 | - | - |
| `Lagrange.Hosting.Schema` | public | 282 | 11 | - | sandbox/FR-001 |
| `Lagrange.Hosting.ApplicationEnv` | public | 278 | 10 | - | sandbox/FR-108, sandbox/FR-242 |
| `Lagrange.Hosting.PaymentWebhook` | public | 274 | 7 | - | sandbox/FR-244, sandbox/FR-245 |
| `Lagrange.Hosting.Reconcile` | public | 269 | 3 | - | sandbox/FR-295 |
| `Lagrange.Hosting.Attachment` | public | 247 | 0 | - | sandbox/FR-251 |
| `Lagrange.Hosting.NetworkGrant` | public | 225 | 4 | - | - |
| `Lagrange.Hosting.PendingContraction` | public | 200 | 0 | - | - |
| `Lagrange.Hosting.ApplicationSetting` | public | 193 | 3 | - | sandbox/FR-242 |
| `Lagrange.Hosting.Destroy` | public | 186 | 3 | - | - |
| `Lagrange.Hosting.Hosts` | public | 183 | 10 | - | agents/FR-295 |
| `Lagrange.Hosting.RestoreGaps` | public | 183 | 2 | - | - |
| `Lagrange.Hosting.Extension` | public | 182 | 8 | platform/FR-034 | - |
| `Lagrange.Hosting.ReencryptCredentials` | public | 178 | 3 | - | - |
| `Lagrange.Hosting.FullstackImage` | public | 177 | 9 | - | - |
| `Lagrange.Hosting.Artifact` | public | 164 | 0 | - | - |
| `Lagrange.Hosting.PaymentConnection` | public | 158 | 0 | - | sandbox/FR-244, sandbox/FR-245 |
| `Lagrange.Hosting.Environment` | public | 152 | 0 | - | sandbox/FR-247, sandbox/FR-248 |
| `Lagrange.Hosting.StripeConnect` | public | 142 | 12 | - | sandbox/FR-244, sandbox/FR-245 |
| `Lagrange.Hosting.Telemetry` | public | 130 | 6 | - | - |
| `Lagrange.Hosting.Installation` | public | 127 | 0 | - | sandbox/FR-243 |
| `Lagrange.Hosting.Restore` | public | 119 | 2 | - | agents/FR-335 |
| `Lagrange.Hosting.Registry` | public | 118 | 6 | - | - |
| `Lagrange.Hosting.Script` | public | 117 | 5 | - | agents/FR-310, agents/FR-316 |
| `Lagrange.Hosting.Slots` | public | 112 | 14 | - | - |
| `Lagrange.Hosting.NextStepOffer` | public | 109 | 0 | - | - |
| `Lagrange.Hosting.ApplicationSettingChange` | public | 106 | 0 | - | sandbox/FR-242 |
| `Lagrange.Hosting.AiToken` | public | 105 | 5 | metering/FR-028 | - |
| `Lagrange.Hosting.Egress` | public | 92 | 3 | - | - |
| `Lagrange.Hosting.Project` | public | 87 | 0 | - | - |
| `Lagrange.Hosting.KnownHosts` | public | 55 | 3 | - | sandbox/FR-246 |
| `Lagrange.Hosting.Sandboxes` | extension | 53 | 3 | - | sandbox/FR-251 |
| `Lagrange.Hosting.RoutingTargets` | public | 52 | 4 | platform/FR-012 | routing/FR-033 |
| `Lagrange.Hosting.ProvenVersion` | public | 49 | 3 | - | sandbox/FR-248 |
| `Lagrange.Hosting.TenantLifecycle` | public | 43 | 1 | platform/FR-013, tenancy/FR-010 | - |
| `Lagrange.Hosting.Actor` | public | 39 | 5 | - | - |
| `Lagrange.Hosting.Product` | extension | 36 | 2 | platform/FR-034 | - |
| `Lagrange.Hosting.SandboxRecord` | public | 32 | 0 | - | - |

### lagrange/hosting/beam

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Hosting.Beam.Placements` | public | 524 | 15 | - | sandbox/FR-279, sandbox/FR-283, sandbox/FR-288 |
| `Lagrange.Hosting.Beam.Gateway` | public | 377 | 0 | - | sandbox/FR-280, sandbox/FR-288, sandbox/FR-292 |
| `Lagrange.Hosting.Beam.Placement` | public | 218 | 0 | - | sandbox/FR-288 |
| `Lagrange.Hosting.Beam.GatewaySample` | public | 137 | 1 | - | deployment/FR-035 |
| `Lagrange.Hosting.Beam.SandboxSample` | public | 126 | 1 | - | sandbox/FR-287 |

### lagrange/hosting/data_store

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Hosting.DataStore.Connection` | public | 200 | 5 | - | - |

### lagrange/hosting/publish

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Hosting.Publish.MigrationClassifier` | public | 301 | 3 | - | - |
| `Lagrange.Hosting.Publish.Steps` | public | 265 | 13 | - | sandbox/FR-115, sandbox/FR-249 |
| `Lagrange.Hosting.Publish.Prover` | extension | 40 | 2 | - | sandbox/FR-248 |
| `Lagrange.Hosting.Publish.Walker` | extension | 28 | 1 | - | sandbox/FR-115 |

### lagrange/hosting/routing

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Hosting.Routing.DomainRegistration` | public | 398 | 0 | - | - |
| `Lagrange.Hosting.Routing.AuthorizationRecord` | public | 244 | 4 | platform/FR-026 | routing/FR-031 |
| `Lagrange.Hosting.Routing.Verification` | public | 239 | 11 | accounts/FR-013 | - |
| `Lagrange.Hosting.Routing.AuthorizationLedger` | public | 194 | 9 | - | - |
| `Lagrange.Hosting.Routing.Label` | public | 181 | 11 | - | - |
| `Lagrange.Hosting.Routing.Verify` | public | 178 | 7 | - | - |
| `Lagrange.Hosting.Routing.Address` | public | 172 | 5 | - | - |
| `Lagrange.Hosting.Routing.RouteSource` | public | 172 | 3 | - | - |
| `Lagrange.Hosting.Routing.CrawlerFile` | public | 170 | 1 | - | - |
| `Lagrange.Hosting.Routing.Derive` | public | 142 | 7 | - | - |
| `Lagrange.Hosting.Routing.Telemetry` | public | 118 | 11 | - | - |
| `Lagrange.Hosting.Routing.Origin` | public | 97 | 6 | - | - |
| `Lagrange.Hosting.Routing` | public | 93 | 0 | - | - |
| `Lagrange.Hosting.Routing.IssuedHostname` | public | 73 | 0 | - | routing/FR-057 |
| `Lagrange.Hosting.Routing.HostResolution` | public | 70 | 1 | - | - |
| `Lagrange.Hosting.Routing.EdgePush` | public | 57 | 2 | - | - |
| `Lagrange.Hosting.Routing.Targets` | extension | 37 | 4 | platform/FR-012 | - |

### lagrange/hosting/routing/changes

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Hosting.Routing.Changes.NormalizeHostname` | public | 169 | 8 | - | - |

### lagrange/hosting/senders

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Hosting.Senders.SendEnvironmentStoppedEmail` | public | 86 | 1 | - | - |

### lagrange/hosting/workers

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Hosting.Workers.DeploymentWorker` | public | 225 | 6 | - | - |
| `Lagrange.Hosting.Workers.IdleSandboxSweepWorker` | public | 204 | 3 | - | sandbox/FR-250 |
| `Lagrange.Hosting.Workers.RestartApplication` | public | 134 | 2 | - | sandbox/FR-284 |
| `Lagrange.Hosting.Workers.SampleGateways` | public | 118 | 2 | - | deployment/FR-035, sandbox/FR-287 |
| `Lagrange.Hosting.Workers.AwaitCapacity` | public | 95 | 5 | - | sandbox/FR-279 |
| `Lagrange.Hosting.Workers.ReleaseSweep` | public | 95 | 6 | - | sandbox/FR-251 |
| `Lagrange.Hosting.Workers.NotifyRunFailureWorker` | public | 93 | 4 | - | - |
| `Lagrange.Hosting.Workers.NotifyEnvironmentStoppedWorker` | public | 92 | 2 | - | - |
| `Lagrange.Hosting.Workers.GatewayHeartbeat` | public | 89 | 3 | - | sandbox/FR-281 |
| `Lagrange.Hosting.Workers.ApplyEgressWorker` | public | 63 | 2 | - | - |
| `Lagrange.Hosting.Workers.RestartSandbox` | public | 54 | 2 | - | sandbox/FR-281 |
| `Lagrange.Hosting.Workers.StartApplication` | public | 41 | 2 | - | sandbox/FR-285 |
| `Lagrange.Hosting.Workers.InstallApplicationSecretsWorker` | public | 38 | 2 | - | - |
| `Lagrange.Hosting.Workers.RegisterPaymentWebhook` | public | 37 | 2 | - | sandbox/FR-245 |
