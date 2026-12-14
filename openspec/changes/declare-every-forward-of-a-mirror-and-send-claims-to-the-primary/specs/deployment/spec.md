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

## MODIFIED Requirements

### Requirement: `deployment/FR-478` - one fleet file derives every link between hosts

A fleet file SHALL be an Elixir map `%{hosts: [row]}`, each row holding `name` (the host's inventory name), `ssh` (`owner@address`, the account that owns the host's mirrors), `role` (`:loop` or `:check`), `products` (repository names), `dir` (its host repository, relative to the fleet file), and the public keys `host_key` and `fleet_key` when recorded. `LagrangeHost.Fleet.derive/2` SHALL give, for one host and from the rows alone:

- `forwards`: for each product, the hosts holding it in row order form a chain, and the host forwards the product's mirror to the next one, `<ssh>:/srv/git/<product>.git`;
- `authorized`: the `fleet_key` of each host that forwards to it, routes heavy runs to it, or holds a product whose chain it heads (its claims and ids, `deployment/FR-2303`), prefixed `restrict` on a check host and `restrict,command="git-shell -c \"$SSH_ORIGINAL_COMMAND\""` on a loop host;
- `peers`: the address and `host_key` of each host it forwards to or routes to, and the head of each product it holds when that head is another host;
- `seats`: for a loop host, the seats file text naming, per product it holds, each check host holding that product as a seat with the check host's mirror as its `remote`; none for a check host.

A row with a duplicate `name`, a `role` outside the two, or a missing `ssh` SHALL be refused, naming the row.

#### Scenario: a three-host chain {#deployment/FR-478/S1}
- **GIVEN** rows `dev` (loop: lagrange, resher), `check` (check: lagrange, resher) and `loop2` (loop: lagrange, axonn), each with a `fleet_key`
- **WHEN** each host's values are derived
- **THEN** `dev` forwards both products to `check`, `check` forwards lagrange to `loop2`, `loop2` forwards nothing; `check` authorizes `dev`'s key with `restrict`, `loop2` authorizes `check`'s key with the `git-shell` command, `dev` authorizes the keys of `check` and `loop2` with the `git-shell` command, and `dev` is a peer of `check` and `loop2`

#### Scenario: a loop host's seats are the check hosts of its products {#deployment/FR-478/S2}
- **GIVEN** the rows of S1
- **WHEN** the seats of `dev`, `loop2` and `check` are derived
- **THEN** `dev`'s seats file names `check` for lagrange and resher, `loop2`'s names `check` for lagrange only, and `check` has none

#### Scenario: a malformed row is refused {#deployment/FR-478/S3}
- **GIVEN** a fleet with two rows named `dev`
- **WHEN** it is read
- **THEN** it is refused naming `dev`
