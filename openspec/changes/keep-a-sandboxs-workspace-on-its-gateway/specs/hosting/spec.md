## ADDED Requirements

### Requirement: `sandbox/FR-1558` — a workspace lives on its home gateway

Each workspace SHALL have exactly one home gateway, and its files SHALL live
on that gateway's local disk at the path the platform names for it today. No
other host SHALL serve that workspace's files while it has that home. The
platform host's own gateway SHALL be a home like a remote one. A workspace
with no recorded home SHALL be treated as homed on the platform host's
gateway, so a product that never adds a remote gateway keeps today's layout.

#### Scenario: a remote home holds the files {#sandbox/FR-1558/S1}
- **GIVEN** a workspace homed on the remote gateway `acme-gw2`
- **WHEN** the platform resolves that workspace for a read
- **THEN** it resolves to `acme-gw2` and the platform's own path for it is never opened

#### Scenario: no home means the platform host {#sandbox/FR-1558/S2}
- **GIVEN** a workspace with no home row
- **WHEN** the platform resolves it
- **THEN** it resolves to the platform host's gateway, and the read opens the local path as it does today

#### Scenario: one home at a time {#sandbox/FR-1558/S3}
- **GIVEN** a workspace homed on one gateway
- **WHEN** a second home is claimed for the same workspace
- **THEN** the claim is refused and the first home stands

### Requirement: `sandbox/FR-1559` — the platform reaches a remote workspace through its home in coarse requests

The platform SHALL read, write, list, delete and run git in a workspace homed
on a remote gateway through that gateway's workspace service, over the link
that the gateway client already uses (`sandbox/FR-337`), and through no
shared filesystem. Each operation SHALL take one round trip, and a tree
listing with sizes and modification times SHALL be one request whatever the
number of files. Each request SHALL act inside that one workspace's root, and
a path that leaves it SHALL be refused. A result SHALL equal the result of
the same operation on a local workspace.

#### Scenario: the same answers as local {#sandbox/FR-1559/S1}
- **GIVEN** generated sequences of writes, reads, deletes, listings and git commits
- **WHEN** each sequence runs against a local workspace and against a workspace behind the gateway service
- **THEN** every read, listing and `git log` answers the same in both

#### Scenario: a tree is one request {#sandbox/FR-1559/S2}
- **GIVEN** a remote workspace of 12,000 files
- **WHEN** the studio lists its tree
- **THEN** the platform sends one request to the gateway for it

#### Scenario: a path outside the workspace is refused {#sandbox/FR-1559/S3}
- **GIVEN** a remote workspace
- **WHEN** a request names `../other/secret`, an absolute path, or a symlink inside the workspace that points outside it
- **THEN** the gateway refuses it, reads and writes nothing, and the platform gets an error naming the path

### Requirement: `sandbox/FR-1560` — the work that reads many files runs on the home gateway

The agent harness, a build step that runs a command in a workspace, a test
run and a release build SHALL run on the workspace's home gateway, in the
gateway's confinement, as the gateway account, with the workspace as their
working directory. Their output, exit status and the agent's event stream
SHALL reach the platform over the link as they do from a local run. A
credential a run needs SHALL reach the gateway with that run's start and SHALL
NOT be written to the gateway's disk.

#### Scenario: an agent turn runs at the home {#sandbox/FR-1560/S1}
- **GIVEN** a workspace homed on `acme-gw2`
- **WHEN** the engine starts an agent turn in it
- **THEN** the harness process runs on `acme-gw2` with the workspace as its working directory, and the platform receives the same event stream a local turn produces

#### Scenario: the credential is never stored {#sandbox/FR-1560/S2}
- **GIVEN** an agent turn that needs a model credential, started on a remote home
- **WHEN** the turn ends
- **THEN** no file under the gateway account's home, the workspace or `/tmp` holds the credential

### Requirement: `sandbox/FR-1561` — a workspace moves whole, verified, while its sandbox is stopped

A workspace SHALL move to another home only while no sandbox of it runs and
no agent turn or build holds it. The move SHALL copy the files, the git
history and the agent's home, verify the copy against a manifest of every
path, size, mode and content hash taken on the source under the workspace's
lock, and only then record the new home. A move that fails at any step SHALL
leave the old home recorded and the old copy unchanged. After a move the old
copy SHALL stay on the old host until the operator removes it. A person whose
workspace is moving SHALL see their preview as starting, never as failed, and
a start during a move SHALL wait for it.

#### Scenario: verified, then switched {#sandbox/FR-1561/S1}
- **GIVEN** a stopped workspace homed on the platform host
- **WHEN** it moves to `acme-gw2`
- **THEN** the manifests of both copies are equal before the home row changes, and the old copy is still on the platform host afterwards

#### Scenario: a bad copy keeps the old home {#sandbox/FR-1561/S2}
- **GIVEN** a move whose copy loses one file
- **WHEN** the manifest check runs
- **THEN** the move fails, the home stays the platform host, and the workspace starts there as before

#### Scenario: a running sandbox is not moved {#sandbox/FR-1561/S3}
- **GIVEN** a workspace whose sandbox is running or whose agent turn is in progress
- **WHEN** a move is asked for
- **THEN** the move is refused with the reason, and nothing is copied

#### Scenario: a start during a move waits {#sandbox/FR-1561/S4}
- **GIVEN** a workspace in the middle of a move
- **WHEN** its owner opens the preview
- **THEN** the preview shows starting, and the sandbox starts at the new home once the move ends

### Requirement: `sandbox/FR-1562` — a gateway backs up the workspaces it holds

A gateway that is the home of any workspace SHALL take the product's file
snapshot of its tenants root on the same schedule as the platform host, into
the product's backup repository, tagged with its host name. A restore drill
SHALL restore one workspace from that snapshot. A gateway whose last snapshot
is older than twice the schedule SHALL raise the same alert the platform
host raises.

#### Scenario: the gateway's snapshot is in the repository {#sandbox/FR-1562/S1}
- **GIVEN** the backup units rendered for a gateway `acme-gw2` with tenants root `/var/lib/acme/tenants`
- **WHEN** the units are read
- **THEN** the snapshot backs up `/var/lib/acme/tenants` with `--one-file-system`, tags it `acme-gw2`, and its timer matches the platform host's

### Requirement: `sandbox/FR-1563` — the studio sees changes in a remote workspace

The studio SHALL receive file change events from a workspace on a remote
home, as it receives them from a local one, while a person has that workspace
open. Events SHALL be sent by the home gateway over the link, coalesced at
most every 250 ms, and SHALL stop when no one has the workspace open.

#### Scenario: an edit on the gateway reaches the studio {#sandbox/FR-1563/S1}
- **GIVEN** a person with a remote workspace open in the studio
- **WHEN** the agent writes `lib/app.ex` on the home gateway
- **THEN** the studio receives a change event for `lib/app.ex` within one second

### Requirement: `sandbox/FR-1564` — a gateway converges on a fresh host in one run

`gateway.yml`, run once against a fresh Ubuntu host listed in the `gateway`
group, SHALL end with every gateway task done and no manual step on that
host. In particular it SHALL create the product's state directory before the
sandboxes' image, install `lagrange-as` before any task that runs it, read the
platform's launch key whatever the `--limit`, disable a bwrap profile that a
package owns rather than refuse, tolerate a masked unit that was never loaded,
and give the prewarm confinement the host's name resolution.

#### Scenario: a fresh host converges {#sandbox/FR-1564/S1}
- **GIVEN** a fresh Ubuntu 26.04 host with `apparmor`'s `bwrap-userns-restrict`, a systemd-resolved stub `/etc/resolv.conf`, and no `/var/lib/<product>`
- **WHEN** `gateway.yml` runs once with `--limit` naming only that host
- **THEN** it ends with no failed task, and a second run reports no change

## MODIFIED Requirements

### Requirement: `sandbox/FR-337` — a gateway-client sandbox is placed on a remote gateway first

A sandbox whose workspace has a home SHALL be placed on that home gateway
(`sandbox/FR-1558`). A sandbox whose workspace has no home yet SHALL be placed
on an available remote gateway whose link has answered, the one with the most
free memory, and on the platform host's own gateway only when no remote
gateway has room for it; that gateway SHALL become the workspace's home. When
the gateway a sandbox must go to has no room, idle sandboxes SHALL be stopped
on it, as `sandbox/FR-325` orders them, and a start that finds no idle one
SHALL wait as `sandbox/FR-343` orders it. When no gateway has room for a
sandbox without a home, idle sandboxes SHALL be stopped on the remote gateways
first, and on the platform host only when that freed no room. A remote gateway
whose link has not answered SHALL take no placement. A sandbox running in the
platform node's own host SHALL be placed on the platform host's gateway only.
Every request about a sandbox SHALL reach the gateway its placement names.

#### Scenario: remote while it has room, then local {#sandbox/FR-337/S1}
- **GIVEN** a remote gateway with room for two sandboxes, its link answered, and a platform gateway with room for three
- **WHEN** three gateway-client sandboxes of workspaces with no home start
- **THEN** the first two are placed on the remote gateway and the third on the platform gateway, and each gateway becomes its workspace's home

#### Scenario: eviction follows the same order {#sandbox/FR-337/S2}
- **GIVEN** both gateways full, the remote one of idle previews or of busy ones, the platform one of idle previews
- **WHEN** a gateway-client sandbox of a workspace with no home starts
- **THEN** with idle previews on the remote gateway, one of them is stopped and the start is placed there, and nothing on the platform gateway is stopped
- **AND** with only busy sandboxes on the remote gateway, an idle preview on the platform gateway is stopped and the start is placed there

#### Scenario: no placement before the link answers {#sandbox/FR-337/S3}
- **GIVEN** a remote gateway with room whose link has not answered
- **WHEN** a gateway-client sandbox of a workspace with no home starts
- **THEN** it is placed on the platform gateway

#### Scenario: a homed workspace goes home {#sandbox/FR-337/S4}
- **GIVEN** a workspace homed on a remote gateway with less free memory than the platform gateway
- **WHEN** its sandbox starts
- **THEN** it is placed on its home gateway

### Requirement: `sandbox/FR-339` — a remote gateway runs its own gateway over its own workspaces

A remote gateway host SHALL run the ex_sandbox gateway release the platform
locks, as its gateway account, with the workspaces it is home to on its own
disk at the platform's tenants path. It SHALL mount no filesystem from the
platform host. The gateway account's subordinate id range SHALL equal the
platform account's, and no other account on the gateway host SHALL hold ids
in it. The platform host's own gateway unit SHALL bind nothing.

#### Scenario: the remote unit holds its own workspaces, the platform's binds nothing {#sandbox/FR-339/S1}
- **GIVEN** the gateway unit rendered for the platform host and for a remote gateway account `acme-gw`
- **WHEN** each unit is read
- **THEN** the remote one runs as `acme-gw`, reads its workspaces at `/var/lib/acme/tenants` on a local filesystem, and neither requires nor binds a network mount
- **AND** the platform one runs as `acme` and binds nothing

## REMOVED Requirements

### Requirement: `sandbox/FR-342` — a workspace is the platform account's again before a remote start

**Reason**: A workspace is no longer shared between the platform account and a gateway account over NFS (`sandbox/FR-339`, modified). Its home gateway's account owns it, so there is nothing to hand back before a start.

**Migration**: The helper `lagrange-workspace-reclaim`, its sudoers line and `Lagrange.Hosting.Beam.WorkspaceReclaim` are removed once the last NFS-shared placement has moved (tasks 7.2). A move runs the same ownership fix as part of its copy (`sandbox/FR-1561`).
