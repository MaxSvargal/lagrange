## ADDED Requirements

### Requirement: `coding-loop/FR-1641` - a pack runs git in the worktree it packs and leaves the node's working directory alone

The snapshot, base and bundle of a routed gate's pack SHALL run git with the packed worktree as the command's directory, for `Lagrange.Loop.Gate.Bundle` and `Gatehouse.HeavyRun.Remote` alike, and SHALL NOT change the VM's working directory.

#### Scenario: two packs at once each bundle their own tree {#coding-loop/FR-1641/S1}
- **GIVEN** two worktrees A and B with different trees and a stub seat whose mirror holds both histories
- **WHEN** a pack of A and a pack of B run at the same time in one VM
- **THEN** A's bundle holds A's tree, B's bundle holds B's tree, and `File.cwd!/0` read during both packs is the VM's directory from before

### Requirement: `coding-loop/FR-1642` - a pack error on the bundle route is a local refusal

When the pack of a bundle-routed gate fails on the submitting host, the check SHALL record the route `place` `local`, `seat` nil and a `reason` starting `not ready here: `, and SHALL log `route: not ready here: REASON; running here`, naming no seat.

#### Scenario: a mirror with no commit of the history is not the seat's refusal {#coding-loop/FR-1642/S1}
- **GIVEN** a worktree whose branch history the seat's mirror does not hold, and a loop host over its floor
- **WHEN** a routed precommit runs
- **THEN** the route map is `place: local`, `seat: nil`, its reason starts `not ready here: `, and the log names no seat

### Requirement: `coding-loop/FR-1643` - the staging prepush is graded under the host's route floor

The default grade of `Lagrange.Loop.Staging` SHALL run through `Gate.on_host/2` with the loop host's profile, so that over the floor it sends the tree as a bundle as `coding-loop/FR-764` says. A grade a caller passes SHALL be used as it is.

#### Scenario: a staging prepush over the floor sends a bundle {#coding-loop/FR-1643/S1}
- **GIVEN** a host profile with `route_floor: 1`, a load reader that answers 3 per core and a stub seat
- **WHEN** staging grades a head with its default grade
- **THEN** the stub received one bundle and no Mix command ran in the worktree
