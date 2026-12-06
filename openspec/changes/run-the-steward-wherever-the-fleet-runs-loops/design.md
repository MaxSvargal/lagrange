## Context

The fleet file (`deployment/FR-478`, `packages/lagrange_host/lib/lagrange_host/fleet.ex:1`) already says which host runs loops (`role: :loop`) and feeds each host's converge its derived variables (`deployment/FR-479`). The steward and the health pass are still switched by one inventory boolean, `lagrange_steward_enabled` (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:343`), and the steward's policy is an inventory string (`lagrange_steward_policy`, `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:340`). A host move that updates the fleet leaves both behind.

## Decisions

### D1. The fleet is the one source

`LagrangeHost.Fleet.derive/2` adds `steward: true` and `steward_policy: TEXT` to the derived values of a row whose roles include `:loop`, from the fleet's top-level `steward:` key. The role reads `lagrange_fleet.steward` in place of `lagrange_steward_enabled`, and `lagrange_fleet.steward_policy` in place of `lagrange_steward_policy`. The estate's platform entries (`lagrange_platform_steward`, `deployment/FR-459`) are still put first in `allow:`. Both inventory variables are removed (remove over toggle); a converge of a fleet host that still sets one fails at its first task naming the variable and `steward:` in the fleet file. A host repository without a fleet keeps no steward, as a host without the role does today.

### D2. A host that leaves the loop role is cleaned up

A row without `:loop` gets `lagrange-steward.timer`, `lagrange-steward.service` and `lagrange-health.timer` stopped, disabled and removed, through the role's existing prune of files carrying the role's header (`deployment/FR-400`). The steward's account and checkout stay; they hold no key.

### D3. The no-loop read

The watch records each tick's time per repository for the health pass (`coding-loop/FR-1616`). The steward reads that record before it builds a repository's triggers: no tick on this host within three of the watch's periods means no loop runs against this database here. The pass then makes no decision for the repository and opens the alert item `alert:steward:no_loop:REPO` through `Lagrange.Loop.HealthPass`'s item path, which closes it with a `resolved` event at the first pass that finds a fresh tick. Fail closed: a database it cannot read counts as no tick.

## Risks / Trade-offs

- A watch paused on purpose (`pause`) also stops ticking. The steward's hold is the same pause (`coding-loop/FR-517`); a paused repository is skipped before this read, so a pause raises no alert.
- The first converge after landing needs the fleet's `steward:` key. The refusal names it; the host keeps its old units until then.

## Migration Plan

Move each host inventory's `lagrange_steward_policy` text into the fleet file's `steward:` in the host repository, drop `lagrange_steward_enabled`, converge each loop host.

## Open Questions

None.

## Forward review

### Related changes

- `describe-the-host-fleet-in-one-file`: the fleet file and `derive/2` this draft extends.
- `alert-the-orchestrator-when-an-automaton-fails`: the health pass and alert items D3 uses.
- `pass-every-repository-the-steward-policy-names`: the per-repository passes D3 guards.
- `run-each-steward-pass-on-a-prebuilt-tree`: the same steward units, independent.

### Options

Two-way door: A per-host policy in the fleet row: rejected, it would bring back the copy that went stale.

### Load and time budget

One indexed read of the tick record per repository per pass.

### Complexity

O(fleet rows) per derive; O(repositories) tick reads per pass.

### Resource bounds

One alert item per repository at most.

### Recursion and re-entry

None.

### Failure and degraded mode

An unreadable database or tick record: no decision, one alert.

### Security and tenancy

The policy stays root-owned and read-only to the steward (`coding-loop/FR-366`).

### Public interface

The fleet file's `steward:` key; the removed inventory variables.

### Observability

The alert item `alert:steward:no_loop:REPO`; the converge's refusal line.

### Second and third step

The fleet's `steward:` key could carry per-product grants (`read-the-stewards-standing-grants-from-one-table`); a loop move could hand over the steward's state file.

### Grounding

`packages/lagrange_host/lib/lagrange_host/fleet.ex:1`,
`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:343`,
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml:79`,
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml:133`.
