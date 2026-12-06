## ADDED Requirements

### Requirement: `deployment/FR-2042` - a fleet declares its git primary, and every chain starts there

A fleet file MAY name `primary:`, the inventory name of a loop row; without it the first loop row SHALL be the git primary. A `primary` that names no row, or a check row, SHALL be refused on read, naming it. Each product's forward chain SHALL start at the primary when it holds the product, followed by the product's other hosts in row order. `LagrangeHost.Fleet.derive/2` SHALL give each host `name`; `primary`, true when it heads the chain of every product it holds; and `targets`, for each product whose chain it does not head, the url of the head's mirror (`primary`) and the names of the hosts that forward that product to it (`from`): its predecessor in the chain and each loop host that routes heavy runs to it and holds the product.

#### Scenario: without `primary` the first loop row heads each chain {#deployment/FR-2042/S1}
- **GIVEN** rows `dev` (loop: lagrange, resher), `check` (check: lagrange, resher) and `loop2` (loop: lagrange, shop) and no `primary`
- **WHEN** each host's values are derived
- **THEN** `dev` is the primary with no targets, `check` is a target of `dev`'s lagrange from `dev` and `loop2` and of `dev`'s resher from `dev`, and `loop2` is a target of `dev`'s lagrange from `check`

#### Scenario: a declared primary heads each chain it holds {#deployment/FR-2042/S2}
- **GIVEN** the rows of S1 and `primary: "loop2"`
- **WHEN** each host's values are derived
- **THEN** `loop2` is the primary and forwards lagrange to `dev`, `dev` forwards lagrange and resher to `check`, `dev` is a target of `loop2`'s lagrange from `loop2` alone and authorizes `loop2`'s key with the `git-shell` command

#### Scenario: a primary that is a check row or no row is refused {#deployment/FR-2042/S3}
- **GIVEN** a fleet whose `primary` names the check row `check`, then one naming `gone`
- **WHEN** it is read
- **THEN** each is refused naming the value

### Requirement: `deployment/FR-2043` - a forward target's mirror takes pushes only from its forwarders

For each `lagrange_loop_repos` row named in `lagrange_fleet.targets`, the loop_host role SHALL write `lagrange-forward-target` in the row's mirror: a line `primary=URL` and one line `from=NAME` per forwarder. Every other mirror SHALL hold no such file. Every mirror SHALL set `receive.advertisePushOptions`, and a row the fleet derives SHALL carry `forward_from`, this host's name, which the post-receive forward sends as the push option `lagrange-forward=NAME` on each of its pushes. The pre-receive hook of a mirror holding the file SHALL, once armed (`deployment/FR-2047`), refuse a push whose `lagrange-forward` option is missing or names a host the file does not list, before any ref moves, with a message naming the primary's url; a mirror without it SHALL take the push as before. A seeded row whose mirror is a target SHALL not be seeded from the workstation.

#### Scenario: a target admits its forwarders alone {#deployment/FR-2043/S1}
- **GIVEN** a mirror whose target file names the primary and `from=dev`, `from=loop2`, armed by `dev`
- **WHEN** a push arrives with no option, with `lagrange-forward=intruder`, with another option, and with `lagrange-forward=loop2`
- **THEN** the first three are refused naming the primary's url and move no ref, and the last moves main

#### Scenario: a mirror off a target takes every push {#deployment/FR-2043/S2}
- **GIVEN** a mirror without the target file
- **WHEN** a push arrives with and without the option
- **THEN** both move main

#### Scenario: the role writes and removes the target file {#deployment/FR-2043/S3}
- **GIVEN** rows `lagrange` and `shop` and fleet values naming `lagrange` a target of `dev` and `loop2`
- **WHEN** the mirror tasks converge, then converge again without a fleet
- **THEN** the first writes lagrange's file with the primary and both names, none for shop, and push options on both mirrors; the second removes lagrange's file and its `lagrange-forward-armed`

#### Scenario: a fleet forward reaches a guarded target, a client's push does not {#deployment/FR-2043/S4}
- **GIVEN** a converged target mirror admitting `dev`, and a converged source mirror whose row forwards to it with `forward_from: dev`
- **WHEN** a client pushes main to the source, then pushes a new main to the target directly
- **THEN** the target's main is the source's after the first push, whose option arms the target, and the second push is refused naming the primary and leaves it there

### Requirement: `deployment/FR-2044` - `mix host.fleet primary` switches the primary without losing a ref

`mix host.fleet primary NAME [--fleet FILE]` SHALL refuse a NAME the fleet lacks and a NAME that is the primary already, before anything runs. For each product the old primary and NAME share, it SHALL push every head and tag of the old primary's mirror to NAME's, from the old primary as its forward (`lagrange-forward=OLD`) and with no forced refspec; a refusal SHALL stop the switch, naming the refused refs, with the fleet file unchanged and no host converged. Then it SHALL write `primary: NAME`, make a check row NAME a loop row and give the old primary NAME's former role, and converge the old primary first, NAME next, then each host sharing a product with either, by their `dir`, naming a host without one as skipped.

#### Scenario: the refs move, then the fleet flips, then the old primary converges first {#deployment/FR-2044/S1}
- **GIVEN** a fleet `dev` (loop: lagrange, shop), `check` (check: lagrange), `loop2` (loop: lagrange), `other` (loop: axonn)
- **WHEN** `mix host.fleet primary check` runs with scripted transfer and converge
- **THEN** lagrange moves from `dev` to `check`, then `dev`, `check` and `loop2` converge in that order, `other` is not converged, and the fleet names `check` primary, `check` a loop row and `dev` a check row

#### Scenario: a ref that cannot fast-forward stops the switch {#deployment/FR-2044/S2}
- **GIVEN** the fleet of S1 and a transfer refused with a non-fast-forward of `refs/heads/main`
- **WHEN** `mix host.fleet primary check` runs
- **THEN** it fails naming `refs/heads/main`, converges nothing and leaves the fleet file byte for byte

#### Scenario: the primary already, or an unknown host, is refused {#deployment/FR-2044/S3}
- **GIVEN** the fleet of S1
- **WHEN** `mix host.fleet primary dev` and `mix host.fleet primary gone` run
- **THEN** each is refused before any transfer or converge

### Requirement: `deployment/FR-2045` - the fleet alone decides where clients push

With a fleet, a `lagrange_loop_repos` row whose own `forward` names a fleet host's address SHALL stop `mix host.converge` before Ansible runs, naming the row and the fleet: only the fleet forwards between its hosts. The train queue SHALL run only on the fleet's primary (`lagrange_trainq_enabled` false where `lagrange_fleet.primary` is false); on a host that names `lagrange_trainq_account` but is not the primary, the role SHALL stop and disable the train's timer and service and remove their units, keeping the queue's state. Loops, lanes and the train push to their host's own mirror, so a switch of the primary needs no change on any client.

#### Scenario: a row's own forward to a fleet host stops the converge {#deployment/FR-2045/S1}
- **GIVEN** a host repository naming a fleet whose check host is `gate@192.0.2.30`, and a row `resher` with its own `forward: "gate@192.0.2.30:/srv/git/resher.git"`
- **WHEN** `mix host.converge` runs, then runs with that forward pointing outside the fleet
- **THEN** the first stops naming `resher` and the fleet, and the second's derived lagrange row carries `forward_from: dev`

#### Scenario: off the primary the train's units are removed {#deployment/FR-2045/S2}
- **GIVEN** a unit directory holding the train's service and timer and a queue state file
- **WHEN** the role's train-off tasks converge
- **THEN** both units are gone and the state file is unchanged

### Requirement: `deployment/FR-2047` - a target never refuses its forwarder because of converge order

A forward target's guard SHALL arm when a push carries a `lagrange-forward` option naming a host its target file lists: the pre-receive hook SHALL then add that name to `lagrange-forward-armed` in the mirror. While no name of `lagrange-forward-armed` is listed in the target file, the hook SHALL admit a push without such an option and print a warning naming the primary's url; once one is, it SHALL refuse it as `deployment/FR-2043` says. The role SHALL remove `lagrange-forward-armed` wherever it removes the target file. A fleet forward to a mirror that does not advertise push options SHALL be sent again without the option, so a forwarder converged before its target still lands. The fleet's hosts MAY be converged in any order.

#### Scenario: the guard arms on its forwarder's first option {#deployment/FR-2047/S1}
- **GIVEN** a target mirror listing `from=dev`, first unarmed, then armed by `dev`, then armed only by `gone`, a name it no longer lists
- **WHEN** an older forwarder pushes twice without the option to the unarmed one; a newer one pushes with `lagrange-forward=dev`, then a push comes without it; pushes with `lagrange-forward=intruder`, with another option and with none reach the one armed by `dev`; and a push without the option reaches the one armed by `gone`
- **THEN** both older pushes land with a warning and arm nothing; the newer push lands and arms `dev`, and the push after it is refused naming the primary; all three on the armed mirror are refused; and the last lands with a warning

#### Scenario: a forwarder converged first reaches a target without push options {#deployment/FR-2047/S2}
- **GIVEN** a bare mirror that does not advertise push options, and a converged source mirror whose row forwards to it with `forward_from: dev`
- **WHEN** a client pushes main and a lane branch to the source
- **THEN** both reach the target
