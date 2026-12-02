## Context

Workspaces live in one loop image on the platform host
(`/var/lib/<product>/tenants`, `builder_storage`). The gateway role exports it
over NFS on the WireGuard link, and a remote gateway binds the mount into its
unit (`gateway/tasks/workspace.yml`, `release.yml`). Because NFS acts as the
platform account, `lagrange-workspace-reclaim` hands entries back before each
remote start (`sandbox/FR-342`).

Measured on 2026-12-02 in Axonn:

| | value |
|---|---|
| RTT platform to `axonn-gw1` (217.194.148.240) | 0.3 ms |
| RTT platform to `axonn-gw2` (199.68.197.115) | 47 ms |
| workspaces | 262 |
| one workspace | about 187 MB, 12,500 files, 7,500 `.beam` |
| tenants image | 28.7 GB used of 40 GB; `_build` 12.5 GB, `deps` 3.6 GB, `.git` 0.4 GB, `.agent-home` 1 GB |
| `axonn-gw2` | 8 cores, 62 GB RAM, 442 GB RAID1 (408 GB free), Ubuntu 26.04, kernel 7.0 |

At 47 ms a cold start over NFS pays a lookup, a getattr and an open per file:
about 7,500 x 3 x 47 ms, around 18 minutes for the `.beam` files alone before
caching. Attribute caching cuts this but makes the studio's view of agent
edits stale. Any design where the platform and the sandbox share files across
that link is slow or wrong.

The platform touches workspace paths in about 100 places: the storage seam
(`Lagrange.Storage.Filesystem`, `Repository.git/3`, `Workspace.Session`), the
engine `:workspace` port, and many callers that bypass both. The full table,
with caller, file:line and the change for each, is in the operator's journal
`sandbox-host-1202.md` and summarised in D3.

## Goals / Non-Goals

Goals: no file of a remote workspace crosses the link during a sandbox start;
a person sees the same studio and preview behaviour wherever their workspace
lives; the platform host's disk stops growing with workspaces.

Non-goals beyond the proposal's: a distributed filesystem, replication of a
workspace to two homes, and live migration of a running sandbox.

## Decisions

### D1. One home per workspace, recorded on the platform

A new resource `Lagrange.Hosting.Beam.WorkspaceHome` (domain
`Lagrange.Hosting`, table `hosting_beam_workspace_homes`) holds
`workspace` (the storage path key that `Lagrange.Storage.Filesystem` already
derives from tenant and project), `gateway_id`, `state` (`:home` or
`:moving`) and `moved_at`. Identity `one_home_per_workspace` on `workspace`
enforces `sandbox/FR-1558/S3`. No row means the platform host's gateway, so
products and tests that never add a gateway see no change.

Placement reads the home before it picks a gateway
(`Lagrange.Hosting.Beam.Placements`). For a workspace without a home it runs
today's choice and then claims the home in the same transaction as the
placement.

Rejected: a column on `Placement`. A placement ends when its sandbox stops,
and the home must outlive it.

### D2. Transport: the gateway's link, with workspace verbs, not Erlang distribution

The platform already reaches each gateway through `Lagrange.Hosting.Beam.Link`,
a local unix socket that carries `ssh <gateway-account>@<link-address> connect`
to the gateway's socket. The ssh key is the platform's launch key, and the
gateway accepts nothing else. The workspace service uses the same
channel with a second `connect` target (`connect workspace`). The launcher
relays it to a small service in the gateway release, which runs as the gateway
account. Its verbs:

| verb | answer | used by |
|---|---|---|
| `tree(root, opts)` | paths with size, mtime, mode, in one frame | Studio tree, Dossier, IntegrationCards |
| `read(path)`, `read_many(paths)` | bytes | Studio read, Session load, Declaration |
| `write(path, bytes, mode)`, `write_many` | ok, mtime | Session save, place_image, EnvFile |
| `delete(path)`, `mkdir_p(path)`, `rename(a, b)` | ok | Session, Materializer |
| `git(argv)` | exit, stdout, stderr | `Repository.git/3` |
| `run(argv, env, opts)` | streamed stdout and stderr, exit | build steps, tests, `mix release`, the agent harness |
| `watch(on \| off)` | change events | `Watcher` |
| `receive(manifest)` / `manifest()` | rsync target, manifest | the move |

Every verb resolves its path against the workspace root with
`Path.safe_relative/2` and refuses symlinks that point outside
(`sandbox/FR-1559/S3`).

Rejected: Erlang distribution between the platform node and a gateway node.
Distribution gives full trust in both directions. A gateway runs tenant code,
so a sandbox escape there would control the platform's node and its database.
The narrow verb set keeps a gateway compromise inside that gateway.
Rejected: NFS or SSHFS with aggressive caching. That gives stale reads in the
studio and the same start-time cost on a cold cache.

### D3. One seam, every caller on it, a gate to keep it so

`Lagrange.Storage.Filesystem` gets a backend behaviour
`Lagrange.Storage.Backend` with `Local` (today's `File` and `System.cmd`
calls, unchanged) and `Gateway` (the verbs of D2). It resolves a workspace to
its backend through `WorkspaceHome`. `Repository.git/3`, `Workspace.Session`
and the engine `:workspace` port call the backend. The callers that bypass
the seam today move onto it, in groups:

| group | callers (Axonn and Lagrange) | change |
|---|---|---|
| studio reads | `Studio.Workspace` walk and read, `IntegrationCards`, `Planning.Dossier`, `ProjectWorkspace.place_image` | `Backend.tree/read/write` |
| git | `Design.Backend.AppRelease` (`git -C`), every `System.cmd("git", ...)` on a `RunWorkspace.path` | `Repository.git/3` |
| build and design steps | Build.Acceptance, AppPlan, BackendLane, FullstackStage, ProtectedRegions, Proof, Renders, Roles.Coder/Verifier, Design.Backend.*, Design.Materializer, Declaration.Backfill, Catalog, DesignFlow.Handoff, Engine Recording/Pipeline/StageExecution/Restore/ReplayWorker/Roles.Model/Waiting/RawStream/Guard | the engine `:workspace` port; commands through `run` |
| agent harness | `ModelAccess.CLI.Launch`, `CLI.Stream`, `CLI.Input`, `API.Shell`, `API.Tools`, `ModelAccess.API` | D4 |
| publish | `Publish.Plan`, `Phases` (`mix release`, `cp -an`), Candidate, Migrate, ProvenVersion, Schema, Declaration, ApplicationEnv, Restore, RestoreGaps, MaterializedApp, `Sites.Settle` | `run` and `read`; the release tarball streams back to the platform |
| secrets on disk | `EnvFile`, `Credentials`, `Slots` (`.serving`) | `Backend.write` with mode 0600; never logged |
| assets | `Assets.Materialization` | `Backend.write_many` |
| launch | `Provision.provision_compute`, `Lifecycle.launch`, `WorkspaceProbe`, `NodeLauncher.workspace_bind` | the path is the home's local path; the probe runs at the home |
| watcher | `Watcher` (inotify) | D6 |

Enforcement: a precommit step `workspace_io` (in `source_rules`) fails on a
`File.*`, `System.cmd/3` or `Port.open` whose path argument comes from
`workspace_path`, `run_path`, `planning_path`, `RunWorkspace.path` or
`storage_path` outside `Lagrange.Storage.Backend.Local`. Its allowlist starts
as the list of callers not yet moved and shrinks with each task. The step
passes when that list is empty.

### D4. The agent harness runs at the home

`Lagrange.ModelAccess.CLI.Launch` builds the same argv, environment,
transcripts path, fifo and cgroup settings it builds today, then hands them
to `Backend.run/3`. Locally that is the present `Port`. At a remote home,
the gateway's `run` verb starts it in the gateway's confinement. Its
stdout, stderr and the fifo are relayed as frames on the link, and the
platform's `CLI.Stream` parser reads them unchanged.

The model credential is sent in the `run` frame's environment. The service
passes it to the child's environment and never writes it. `HOME` stays
`<workspace>/.agent-home`, so the agent's own files live with the workspace
and move with it. The CLI binary is installed on each gateway by the
`toolchain` role at the version the platform pins.

The operator offered a separate claude account on the sandbox host. This
design does not need one: each turn carries the platform's credential, as
it does today, so billing and revocation stay on the platform.

### D5. Long jobs run where the files are

`mix release`, `mix test`, `mix deps.get`, `mix compile` and the design
proofs go through `run`. Results that the platform keeps are sent back as
bytes: the release tarball (streamed in 1 MB frames to the platform's
artifact store), test reports and the proof JSON. The platform never reads
`_build` or `deps` file by file.

A publish serves its release from the slot at the home, where `mix release`
built it, so today nothing sends the tarball back; the frame stream is for
a result the platform must keep, when one appears.

### D6. Watcher events from the home

The gateway service watches each workspace that has `watch(on)` on its own
connection, coalesces changes for 250 ms, and sends them as frames on the
link. `Backend.watch/2` relays the frames to its subscriber as the
`{:file_event, pid, {path, events}}` messages `FileSystem` sends, so the
product's `Watcher` subscribes through it for a remote workspace and keeps
its handling. The last session to leave calls `Backend.unwatch/1`, which
sends `watch(off)`.

The service finds changes by comparing size, time and mode of the files
every 250 ms, skipping `.git`, `_build`, `deps` and `node_modules`. This
needs no new dependency and no inotify tools on the gateway; an inotify
watcher replaces the scan if a large workspace makes it show in the
gateway's load.

Limit, kept for now (orchestrator decision 2026-12-03): file times are
whole seconds, so a second write of the same size within the second of the
scan that saw the first is missed until the file changes again. The studio
sees that edit on its next read; inotify or a content hash lifts the limit
when it matters.

### D7. The move

`mix lagrange.hosting.workspace.move WORKSPACE --to GATEWAY` and a batch form
`--from GATEWAY --to GATEWAY --idle-only`. One workspace at a time per
gateway pair, four in parallel by default:

1. Refuse if a placement is active or an engine run holds the workspace's
   `Session`; mark the home `:moving`. A start during `:moving` waits in the
   capacity queue and shows "starting" (`sandbox/FR-343`).
2. Warm copy: `rsync -aHAX --numeric-ids --delete` from the old home to the
   new home over the link, run on the old home, into the new home's
   `receive` path. Ownership is mapped to the new home's gateway account.
3. Take the workspace lock, then a final delta rsync.
4. Manifest on both sides: sorted lines of path, size, mode and sha256;
   `git -C <root> fsck --connectivity-only` and `rev-parse HEAD` equal.
5. If equal, set the home to the new gateway and `state: :home`. If not, set
   `state: :home` on the old gateway and keep both copies. Nothing else
   changes.
6. Rename the old copy to `<root>.moved-<date>` on the old host. Removing it
   is a separate, operator-run step (`mix lagrange.hosting.workspace.prune
   --older-than 7d`), because it deletes production data.

Rollback for one workspace: move it back. The old copy is the fallback if the
new host is lost before the move back.

### D8. Backups on the home

The `backups` role renders `product-files-snapshot` for each host that is a
home. It backs up the local tenants root with `--one-file-system` and the
host tag. The restic repository and passphrase are those the platform host
uses. They reach a gateway through the same escrow the platform host uses,
mode 0600, root-owned. The S3 endpoint is the platform's Garage over the link
address until Garage moves. The disk alert in `alerting` watches the gateway's
tenants root as well.

### D9. Fresh-host converge fixes (`sandbox/FR-1564`)

The first converge of `axonn-gw2` (Ubuntu 26.04.1, 2026-12-02) stopped six
times:

| task | defect | fix |
|---|---|---|
| `base/masked_services.yml` reset-failed | a masked unit that was never loaded makes `systemctl reset-failed` exit 1 | reset only units whose `LoadState` is loaded, or accept "not loaded" lines |
| `gateway/account.yml` launch key | `--limit <gateway>` skips the platform play that reads the key | read the key with `delegate_to` the platform host and `run_once` inside the gateway play |
| `confinement/apparmor_foreign.yml` | the `apparmor` package's `bwrap-userns-restrict` attaches `/usr/bin/bwrap`; the play never removes a package-owned file | when `lagrange_aa_remove_foreign`, disable it the Debian way: a symlink in `/etc/apparmor.d/disable/` and `apparmor_parser -R`; the listing skips disabled files |
| `gateway/facilities.yml` | runs `/usr/local/bin/lagrange-as`, which the `toolchain` role installs later | import `toolchain/as.yml` before `facilities` |
| `storage/image.yml` | `fallocate` into `/var/lib/<product>`, which nothing created on a gateway | create the state directory in `image.yml` before the image |
| `sandbox_prewarm/prewarm-build.sh` | `/etc/resolv.conf` is a link into `/run/systemd/resolve`, which the bwrap does not bind, so `mix deps.get` cannot resolve | bind `/run/systemd/resolve` read-only when it exists |

On `axonn-gw2` the operator's session worked around four of them by hand:
it created `/var/lib/axonn`, removed the package's bwrap profile (a copy is in
`/root`), installed the toolchain first and passed the launch key as an
extra var. The fixes make those steps unnecessary.

### D10. Order of the work

Seam and resource first, so nothing changes for a product without a remote
home. Then the gateway service, the harness, the long jobs and the watcher.
Then the move and the backups. Then the host roles, which drop NFS once no
placement uses it. Each step keeps `axonn-gw1`'s NFS-shared placements
working until the move empties them.

### D11. File verbs on the engine `:workspace` port

`lagrange_engine` depends on `lagrange_storage` only in its tests, so the
engine cannot call `Lagrange.Storage.Backend` itself. The engine
`:workspace` port (`Lagrange.Engine.Workspace`) gains the backend's file
verbs, each taking an absolute path as the backend does: `read/1`,
`write/3`, `append/2`, `ls/1`, `mkdir_p/1`, `exists?/1`, `rm/1`, `rm_rf/1`
and `run/3`. `Lagrange.Platform.Ports.Workspace` delegates them to
`Lagrange.Storage.Backend`; the engine's fake answers them with `File` and
`System.cmd`. Engine callers that touched a workspace or run path with
`File` call these instead.

Raw capture wrote through an open file device. Its sink becomes a small
buffering process that appends through the port, flushing every 64 KB and
at close, so a remote home costs one round trip per flush, not per line.
A sink that is closed or failed disables itself as before. Temporary files
that git reads (a recording's patch, a snapshot's index) live under the
workspace's `.git/`, written through the port, so they sit where git runs.

Rejected: a dependency of `lagrange_engine` on `lagrange_storage`. The port
is how the engine already reaches git and the session, and a product that
binds its own `:workspace` keeps that freedom for files too.

Orchestrator decisions (2026-12-03): the `connect workspace` launcher verb
and the gateway-release service wiring go into `ex_sandbox`, in its own
change; the seam's own files (`backend/local.ex`, `filesystem.ex`,
`repository.ex`) stay permitted by the `workspace_io` rule for good, and task
4.5 deletes only the `allowed:` option.

### Reuse record

- `Lagrange.Hosting.Beam.Link` and the launcher's `connect`: the transport,
  unchanged in kind.
- `Lagrange.Storage.Filesystem`, `Repository.git/3`, `Workspace.Session`,
  `Lagrange.Engine.Workspace` and `Lagrange.Platform.Ports.Workspace`: the
  seam, gaining a backend.
- `ExSandbox` gateway release: hosts the workspace service, so a gateway
  runs one release.
- `Lagrange.Hosting.Beam.Placements`, `Links.ready_ids`, the capacity queue
  of `sandbox/FR-343`: placement by home, and the wait during a move.
- `builder_storage` image tasks and the `storage` role's `image.yml`: the
  gateway's tenants image.
- `backups` role templates and escrow: the gateway's snapshots.
- `rsync`, `sha256sum`, `git fsck`: the move and its verification.
- Considered and not used: Erlang distribution, NFS with caching, SSHFS,
  Garage as a workspace store (object storage cannot serve a `mix compile`).

## Risks / Trade-offs

- A gateway now holds tenant data at rest. Its disk is the only copy between
  snapshots. Mitigation: hourly snapshots (D8), RAID1 on `axonn-gw2`, and the
  old copy kept after a move.
- A credential passes through a host that runs tenant code. It lives in one
  process environment for one turn, as it does on the platform host today,
  where sandboxes also run.
- The link becomes a dependency for studio reads. When it is down, the studio
  shows the workspace as unavailable and keeps the person's unsaved edits in
  the session. No edit is refused or lost.
- About 60 Axonn call sites move. The `workspace_io` gate keeps the count
  honest; until it is empty, a workspace with a remote home is refused by any
  unmoved caller with a logged error, never read from a stale path.

## Migration Plan

1. Land the seam with the `Local` backend only. Gates green, no behaviour
   change.
2. Land the gateway service and `Gateway` backend; converge `axonn-gw2`
   with the D9 fixes and a local tenants image; admit it with no placements.
3. Move one internal test workspace to `axonn-gw2` and run a full studio
   session, an agent turn, a publish and a restore drill.
4. Move idle workspaces in batches of 20 with `--idle-only`. Check the
   manifest report and the studio error rate between batches.
5. When the platform host has no NFS-shared placement left, converge the
   platform and `axonn-gw1` without the export and mount, and remove the
   reclaim helper.
6. The operator prunes the `.moved-*` copies after 7 days.

Rollback at any step: move the affected workspaces back (D7). The NFS path
stays until step 5, so steps 1 to 4 can be undone without touching hosts.

## Operator decisions

2026-12-03, operator (translated): "Apply the recommendations."

- The draft is approved as written.
- Garage moves whole by layout (option A): `axonn-gw2` takes the storage,
  the platform host stays a gateway node so its S3 endpoint is unchanged,
  and the restic repository gets an offsite copy so one disk loss on
  `axonn-gw2` cannot take both workspaces and their backups. The move is
  the operator's act in its own change, outside this one.
- The WireGuard peer for `axonn-gw2` is added live with `wg set` and
  persisted in the role's config, with no interface restart (task 7.1).
