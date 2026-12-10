## ADDED Requirements

### Requirement: `deployment/FR-2302` - a mirror forwards to the fleet's next holders only

`LagrangeHost.Fleet` SHALL derive, per mirror, the list of hosts that hold the product next in the chain. The generated `post-receive` SHALL forward every head and tag to exactly that list. The converge SHALL print the list per mirror and SHALL remove, with a printed line naming it, a forward target the fleet did not derive.

#### Scenario: the primary forwards to the CI mirror {#deployment/FR-2302/S1}
- **GIVEN** a fleet whose primary `a` is followed by `b` for product `p`, and no row naming any other host
- **WHEN** the playbook renders `a`'s `post-receive` for `p`
- **THEN** it forwards to `b` and to no other host

#### Scenario: a forward the fleet does not name is removed {#deployment/FR-2302/S2}
- **GIVEN** a mirror whose hook forwards to a host the fleet does not list
- **WHEN** the converge runs
- **THEN** the hook no longer forwards there and the output names the removed target

### Requirement: `deployment/FR-2303` - claims and ids go to the primary

The `claims` and `ids` remotes of a checkout on a fleet host SHALL be the git primary's mirror of the product, whichever mirror the checkout's `origin` is. A push of `refs/claims/*` or `refs/ids/*` to a forward target SHALL be refused naming the primary's URL, and a claim take SHALL use the primary's remote.

#### Scenario: a claim reaches the primary {#deployment/FR-2303/S1}
- **GIVEN** a lane checkout on the CI host whose `origin` is the CI mirror, and a fleet whose primary is `a`
- **WHEN** the converge sets the checkout's remotes and `ChangeClaim.take` pushes a claim
- **THEN** the push goes to `a`'s mirror and succeeds

#### Scenario: a target names the primary {#deployment/FR-2303/S2}
- **GIVEN** an armed forward target
- **WHEN** a push of `refs/claims/x` arrives without a listed forwarder's option
- **THEN** it is refused with a line naming the primary's URL
