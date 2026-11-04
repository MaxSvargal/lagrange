## Context

`Provision.classify/1` maps every start and provision failure onto the registry's closed set of five causes. `ColdStartWorker.host_causes/0` names three of them, `:mechanism_error`, `:host_unreachable` and `:timeout`, as the host's; every repair pass reads that list: `host_failures/1`, `relaunch_report/1`, the neighbour relaunch after a successful start, and the product's cold-start drift check. `ExSandbox.provision/2` and `start/2` answer `{:capability_unavailable, reports}` when the host lacks a capability the mechanism needs, and the classifier filed that as `:resource_cap`. `ExSandbox.Mechanism.Beam.provision_failure_reason/1` defines `:resource_cap` as the tenant hitting its own limit and `:mechanism_error` as the platform breaking. See proposal.md, Why.

## Goals / Non-Goals

**Goals:** a refused host capability is retried by the passes that already retry host faults, and the records already misfiled come back without a hand edit.

**Non-Goals:** see proposal.md.

## Decisions

- **`:mechanism_error`, not a new cause.** The set is a `one_of` on the registry and the operation record, and `sandbox/FR-296` asks only host or tenant. `Reconcile` already files a host-side fact it recognises (absent at reconciliation) as `:mechanism_error` with its words in the detail, and the allowlist refusal does the same. Alternative: `:host_unreachable`. Rejected: the host answered; it lacked a capability.
- **`:no_capacity` moves with it.** `sandbox/FR-279` makes no room a wait, never a failure, and `Lifecycle` turns it into one. Only a provision that waited out its placement reaches the classifier, and no room on any gateway is not the tenant's limit. It changes operation records only: a failed provision leaves no registry row.
- **The misfiled records are refiled at boot.** `ColdStartWorker.refile_host_refusals/0` rewrites `failed` + `:resource_cap` + a `capability_unavailable` detail to `:mechanism_error` through `mark_failed`, keeping the detail, and `BootRecovery.run/1` calls it before it probes. Upgrading the platform boots it, so the refile needs no operator step, and a second run matches nothing. After it, every repair pass sees the records, and boot recovery's own repairs trigger the neighbour relaunch.
  - Alternative: an upgrader run by `mix lagrange.upgrade`. Rejected: upgraders are Igniter rewrites of the product's sources and config; none touches a database.
  - Alternative: `host_failures/1` also matching the old form. Rejected: the product's drift check reads `host_causes/0` against `failure_reason` alone, so the request path would stay blind, and the platform would carry a matcher for a state that should not exist.
- **Enforcement:** `sandbox/FR-302/S1` and `S2` in `packages/lagrange_hosting/test/lagrange/hosting/workers/cold_start_host_failures_test.exs`, the classification in `provision_plan_test.exs`, and the shape oracle in `classify_by_shape_property_test.exs`.

## Reuse record

- `ColdStartWorker.host_causes/0`, `host_failures/1`, `relaunch_report/1`: unchanged; the fix changes what reaches them.
- `Reconcile.stop_unclaimed/1`: the precedent for a corrective pass in `BootRecovery.run/1` before the probe.
- `Reconcile.mark_absent/2`: the precedent for filing a recognised host fact as `:mechanism_error` with a detail.
- `Lagrange.Product.Upgrade` and the package upgraders: source rewrites only, not a fit for rows.
- `Lagrange.Hosting.Test.Mechanism`: the double the tests install, so `relaunch_report/1` reads a real `:absent` status.

## Risks / Trade-offs

- [`mark_failed` stamps `state_changed_at`] → a refiled record reads as failed since its boot. No pass reads that time for a `failed` record.
- [The refile matches detail text] → the detail is the classifier's own `inspect/2` of the refusal, which names the tag.
