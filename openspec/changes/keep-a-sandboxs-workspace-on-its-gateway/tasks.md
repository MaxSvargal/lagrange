## 1. The home and the seam, local only

- [x] 1.1 Add `Lagrange.Hosting.Beam.WorkspaceHome` as the contract declares, with its migration through `mix ash.codegen`. Write `sandbox/FR-1558/S3` in `packages/lagrange_hosting/test/lagrange/hosting/beam/workspace_home_test.exs` first. Verify S3 and `mix gatehouse.openspec.ash_verify` exit 0. Oracle: dropping the identity lets the second claim through and fails S3.
- [x] 1.2 Add `Lagrange.Storage.Backend` and move today's `File` and `System.cmd` calls of `Lagrange.Storage.Filesystem`, `Repository.git/3` and `Workspace.Session` into `Lagrange.Storage.Backend.Local` unchanged. The resolver answers `Local` for a workspace without a home. Write `sandbox/FR-1558/S2` in `packages/lagrange_storage/test/lagrange/storage/backend_test.exs`. Verify S2 and the existing `lagrange_storage` suite unchanged. Oracle: a resolver that answers a gateway for a missing row fails S2.
- [x] 1.3 Add the `workspace_io` precommit step to `source_rules` (design D3), with an allowlist that holds every bypassing caller in Lagrange and, through the product's `.gatehouse.exs`, in the product. Verify that `mix precommit` is green and that a new `File.read!(workspace_path(...))` outside the backend makes it red. {no-behavior: gate step}

## 2. The gateway's workspace service

- [x] 2.1 Add the workspace service to the gateway release and the `connect workspace` target to the launcher, with the verbs of design D2 and the path check. Write `sandbox/FR-1559/S3` in `packages/lagrange_hosting/test/lagrange/hosting/beam/workspace_service_test.exs` first. Verify S3. Oracle: removing the symlink check lets the escaping link through and fails S3.
  - Orchestrator decision 2026-12-03 (design D11): the `connect workspace` launcher verb and the gateway-release wiring of the service go into `ex_sandbox` in its own change; this lane does not edit `ex_sandbox`.
- [x] 2.2 Add `Lagrange.Storage.Backend.Gateway` over `Lagrange.Hosting.Beam.Link`, and resolve a workspace with a remote home to it. Write `sandbox/FR-1559/S1` as a `stream_data` property in `packages/lagrange_storage/test/lagrange/storage/backend_parity_test.exs` that runs each generated sequence against `Local` and against `Gateway` connected to a service on a temp directory. Write `sandbox/FR-1558/S1` and `sandbox/FR-1559/S2` in the same file. Verify the three. Oracle: a `tree` that drops modes or a `write` that ignores the mode fails S1; a tree read per directory fails S2.

## 3. Callers onto the seam

- [ ] 3.1 Move the studio reads (`Studio.Workspace`, `IntegrationCards`, `Planning.Dossier`, `ProjectWorkspace.place_image`) and `Assets.Materialization` onto the backend, and drop them from the `workspace_io` allowlist. Verify the product's studio suites and `workspace_io`. {no-behavior: same results through the seam; parity is graded by sandbox/FR-1559/S1}
- [ ] 3.2 Move every git call on a workspace (`Design.Backend.AppRelease` and the `System.cmd("git", ...)` callers of the design D3 table) onto `Repository.git/3`, and drop them from the allowlist. Verify the build and design suites and `workspace_io`. {no-behavior: same argv through the seam}
- [ ] 3.3 Move `EnvFile`, `Credentials` and `Slots` onto `Backend.write` with mode 0600, and drop them from the allowlist. Verify their suites and that no log line carries a value. {no-behavior: same files through the seam}
- [x] 3.4 Move the build and design steps and the engine callers of the design D3 table onto the engine `:workspace` port and `Backend.run`, and drop them from the allowlist. Verify the engine and build suites. {no-behavior: same commands through the seam}
  - Lagrange side done (design D11): the port gains `read`, `write`, `append`, `ls`, `mkdir_p`, `exists?`, `rm`, `rm_rf` and `run`; `Pipeline`, `RawStream` (a buffering sink process), `RawCaptureSweepWorker` and `Recording` (patch and snapshot index under `.git/`) use them, and their allowlist rows are gone. The build and design steps belong to Axonn and stay open there.
  - Axonn side open: the build and design steps onto the engine `:workspace` port and `Backend.run`.
  - Lane 2026-12-07: the engine suite passes (59 tests).
  Fault-injection: packages/lagrange_engine/test -- a port verb that reads the platform disk instead of the home (task oracle, not re-injected)
  Caught-by: packages/lagrange_engine/test -- the engine suite

## 4. Work at the home

- [x] 4.1 Route `ModelAccess.CLI.Launch`, `CLI.Stream`, `CLI.Input`, `API.Shell` and `API.Tools` through `Backend.run/3` (design D4). Write `sandbox/FR-1560/S1` and `sandbox/FR-1560/S2` in `packages/lagrange_model_access/test/lagrange/model_access/cli/remote_launch_test.exs` against a gateway service on a temp directory. Verify both. Oracle: a service that writes the run environment to a file fails S2; a relay that drops the fifo frames fails S1.
  - Lane decision 2026-12-07: a harness with a live input needs more than `Backend.run/3` returns, so `Backend.start/3` (callback `start/3`) starts a program and returns a handle that sends data and exit-status messages and accepts write, `:close` and `:terminate` messages. Locally `Backend.Runner` runs it (stdin is a FIFO the launch shell opens and unlinks); at a gateway the service relays `:stdin`, `:stdin_close` and `:cancel` frames, and a dropped link kills the child.
  - Lane decision 2026-12-07: at a remote home the gateway's own confinement applies: no bubblewrap or sandbox-exec wrapper, no cgroup, an environment cleared to the named variables. `codex_cli` and an API tool with an egress limit are refused there (design D4: the harness runs where the workspace is).
  - Lane decision 2026-12-07: host-only code (toolchain grants, bridge sweep, cgroup, port termination) moved to `Cli.Host`; the FIFO code to `Cli.Fifo`. The `workspace_io` allowlist rows for the five files are gone.
  - Lane 2026-12-07: `remote_launch_test.exs` S1 and S2 pass; `backend_start_test.exs` (4 tests) and 116 model access tests pass.
  Fault-injection: packages/lagrange_model_access/test/lagrange/model_access/cli/remote_launch_test.exs -- a service that writes the run environment to a file, or a relay that drops the stdin frames (task oracle, not re-injected)
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/cli/remote_launch_test.exs -- S2 scans for the token, S1 waits for its instruction on stdin
- [x] 4.2 Route the publish phases (`mix release`, `cp -an`, the Restore and Schema readers) through `Backend.run` and `Backend.read`, streaming the release tarball to the artifact store (design D5), and drop them from the allowlist. Verify the publish suites. {no-behavior: same release through the seam}
  - Lagrange side: `mix release` already runs in the sandbox, which placement puts at the home, and `MaterializedApp` starts it from the slot there, so no tarball crosses the link and none is streamed; nothing on the platform reads `_release`. `Phases` (`_release` cleanup, `mix.lock` and `mix.exs` reads, the `cp -an` seed through `Backend.run`, skipped when source and target have different homes), `Migrate`, `Schema`, `Declaration`, `ProvenVersion`, `RestoreGaps`, `ApplicationEnv` and `EnvFile` (mode 0600 through `Backend.write`) go through the backend; their allowlist rows are gone.
  - Lane 2026-12-07: the publish suites pass (51 tests: env file, proven version, declaration, separate versions, publish, materialized app slots, prewarm).
  Fault-injection: packages/lagrange_hosting/test/lagrange/hosting -- a cp -an seed run on the platform host for workspaces homed apart (task oracle, not re-injected)
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting -- the publish suites
- [x] 4.3 Add `watch` to the service and subscribe the `Watcher` through it (design D6). Write `sandbox/FR-1563/S1` in `packages/lagrange_hosting/test/lagrange/hosting/beam/workspace_watch_test.exs`. Verify S1. Oracle: a service that sends events only on `watch(off)` or never coalesces fails S1's one-second bound.
  - Lagrange side: the service verb and `Backend.watch/2`, relaying `FileSystem`-shaped events. Subscribing `Axonn.Studio.Workspace.Watcher` through it for a remote workspace is Axonn's.
  - Axonn side open: subscribe `Axonn.Studio.Workspace.Watcher` through `Backend.watch/2` for a remote workspace.
  - Lane 2026-12-07: `workspace_watch_test.exs` S1 passes (2 tests).
  Fault-injection: packages/lagrange_hosting/test/lagrange/hosting/beam/workspace_watch_test.exs -- a service that sends events only on watch(off) or never coalesces (task oracle, not re-injected)
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/workspace_watch_test.exs -- S1 one-second bound
- [x] 4.4 Make placement read the home and claim it for a workspace without one (design D1). Write `sandbox/FR-337/S4` and update S1 to S3 in `packages/lagrange_hosting/test/lagrange/hosting/beam/gateway_placement_test.exs`. Verify S1 to S4. Oracle: placing by free memory alone fails S4; a placement that does not claim the home fails S1.
  - Written in `pressure_eviction_test.exs`, where S1 to S3 and the remote gateway fixture already live.
  - Lane 2026-12-07: `pressure_eviction_test.exs` and `gateway_placement_test.exs` pass; S1 to S4 are tagged there.
  Fault-injection: packages/lagrange_hosting/test/lagrange/hosting/beam/pressure_eviction_test.exs -- placing by free memory alone, or a placement that does not claim the home (task oracle, not re-injected)
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/pressure_eviction_test.exs -- S4 and S1
  - Orchestrator decision 2026-12-03 (option a): `Spec.workspace_path/1` only derives the path; `Spec.ensure_workspace/2` creates the workspace after placement claimed its home, in `Provision.provision_compute/4` and on each start in `Lifecycle`, so a remote home's workspace is never first made on the platform host.
- [ ] 4.5 Confirm the `workspace_io` allowlist is empty in Lagrange and in Axonn, and delete the allowlist option. Verify `mix precommit` in both. {no-behavior: gate step}
  - Lane 2026-12-07: the Lagrange allowlist is empty (the `allowed:` key is gone from `.gatehouse.exs`; the rule scan flags only the exempt seam file `filesystem.ex`). The option stays in `LagrangeTestKit.SourceRules.WorkspaceIo` while Axonn's `.gatehouse.exs` may still use it.
  - Axonn side open: empty Axonn's `workspace_io` allowlist (Axonn group 3), then delete the `allowed:` option from the rule and run `mix precommit` in both.
  - Orchestrator decision 2026-12-03 (design D11): the seam's own files `backend/local.ex`, `filesystem.ex` and `repository.ex` stay permitted for good; this task deletes only the `allowed:` option.

## 5. The move

- [x] 5.1 Add `mix lagrange.hosting.workspace.move` with the steps of design D7, the `:moving` wait and the refusal. Write `sandbox/FR-1561/S1` to `S4` in `packages/lagrange_hosting/test/lagrange/hosting/beam/workspace_move_test.exs` against two gateway services on temp directories. Verify the four. Oracle: switching the home before the manifest check fails S2; moving with an active placement fails S3; a start during `:moving` that reports failure fails S4.
  - Lagrange side: `Lagrange.Hosting.Beam.WorkspaceMove` (`move/3`, `move_all/3`, `prune/2`) and `mix lagrange.hosting.workspace.move`, which runs it on the serving node through `mix host.eval`, where the links live. The copy goes through the verbs of both homes (`tree` with symlink targets, `read_many` in 8 MB batches, `write_many` with mode and mtime, directories closed last), not rsync: one path for every pair of homes and no gateway-to-gateway channel. There is no workspace lock API; the source manifest is taken before and after the copy and must equal the copy's. A marker file refuses a target that sees the source's own disk (a gateway still mounting the NFS export). The service now lets `mkdir_p`, `lstat` and `rm_rf` reach a workspace root that does not exist yet, and gains `set_aside` and `moved_copies`. Limits: hard links become separate files, and a file the gateway account cannot read fails the move.
  - Orchestrator decision 2026-12-03 (Q4): once the workspace is idle and before the copy, the move runs the platform's ownership fix on the source root (`WorkspaceReclaim.reclaim/1`, the `lagrange-workspace-reclaim` helper through `sudo -n`, where this host has the helper and the path), so files a sandbox subuid owns become readable; a file still unreadable fails the move as before. The `:reclaim` option replaces it in `workspace_move_test.exs`. A gateway with its own tenants image has no such helper yet.
  - Lane 2026-12-07: `workspace_move_test.exs` S1 to S4 pass.
  Fault-injection: packages/lagrange_hosting/test/lagrange/hosting/beam/workspace_move_test.exs -- switching the home before the manifest check, moving with an active placement, a start during moving that reports failure (task oracle, not re-injected)
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/beam/workspace_move_test.exs -- S2, S3 and S4
- [x] 5.2 Add `mix lagrange.hosting.workspace.prune --older-than` that lists the `.moved-*` copies and removes them only with `--yes`. Verify by its test that without `--yes` nothing is removed. {no-behavior: operator tool; prints and deletes on request}
  - Scans a tenants root on the host it runs on (`--root`, default the storage root) for `<workspace>.moved-<YYYY-MM-DD>`; 5.1 must name the copy so. Reaching a remote gateway's copies (over `host.eval` or the link) is open. Not run (operator mode).
  - Orchestrator decision 2026-12-03: `--gateways` runs `WorkspaceMove.prune/2` through `mix host.eval`; it reaches the platform host and every remote gateway with a ready link over the service's `moved_copies` verb.
  - Lane 2026-12-07: `lagrange_hosting_workspace_prune_test.exs` passes (lists without `--yes` and removes nothing; removes only old copies with it).

## 6. Hosts

- [ ] 6.1 Fix the six fresh-host defects of design D9 in `lagrange_host` and `lagrange_hosting` roles. Write `sandbox/FR-1564/S1` in `packages/lagrange_hosting/test/lagrange/hosting/gateway_fresh_host_test.exs` as a converge of `gateway.yml` against a fresh Ubuntu 26.04 container or VM on the check host, followed by a second run. Verify S1. Oracle: reverting any one fix makes the first run fail at its task.
- [x] 6.2 Give a gateway its own tenants image (the `storage` role's `image.yml`, size `lagrange_tenants_size_gb`) and stop binding the NFS mount in its unit when it holds no NFS-shared placement. Update `sandbox/FR-339/S1` in `packages/lagrange_hosting/test/lagrange/hosting/gateway_unit_test.exs`. Verify S1. Oracle: a unit that still requires the NFS mount fails S1.
  - `gateway` role: `lagrange_gateway_nfs_shared` (default: whether the export is mounted now, so `axonn-gw1` keeps it until the operator sets it false in migration step 5) chooses between the NFS share (`workspace.yml`, the unit's bind) and a tenants image at the platform's tenants path, owned by the gateway account, sized `lagrange_tenants_size_gb` (default 40). The unit then requires that local mount and binds nothing.
  - Verify: `mix test test/lagrange/hosting/gateway_unit_test.exs` in `packages/lagrange_hosting`, 4 passed, `sandbox/FR-339/S1` among them. The fresh-host converge of task 6.1 builds the tenants image on a gateway with no NFS share.
  - Fault-injection: the template's local-workspace branch renders `RequiresMountsFor=/var/lib/<product>-gw-mounts/tenants`, the NFS mount.
  - Caught-by: `sandbox/FR-339/S1`, "left: [\"/var/lib/reelsberry-gw-mounts/tenants\"]" against `/var/lib/acme/tenants`.
- [ ] 6.3 Render the backup units on every home gateway (design D8). Write `sandbox/FR-1562/S1` in `packages/lagrange_host/test/backups_gateway_snapshot_test.exs`. Verify S1, and run a restore drill of one workspace on `axonn-gw2` on the check host's copy. Oracle: a snapshot without `--one-file-system` or the host tag fails S1.

## 7. Rollout (operator steps, recorded here as they run)

- [ ] 7.1 Converge `axonn-gw2` with tasks 6.1 to 6.3 landed and pinned in Axonn; add its WireGuard peer on the platform host live with `wg set` (no interface restart, so `axonn-gw1`'s sandboxes see no blip) and persist it in the role's config; admit it; move one internal workspace; run a studio session, an agent turn, a publish and a restore drill. Verify each by its own check and record the timings under this task. {no-behavior: rollout}
- [ ] 7.2 Move idle workspaces from the platform host and `axonn-gw1` to `axonn-gw2` in batches of 20, then converge the platform host and the gateways without the NFS export, mount and reclaim helper, and delete `Lagrange.Hosting.Beam.WorkspaceReclaim`. Verify the move reports, the studio error rate between batches, and that `exportfs -v` on the platform host lists no tenants export. {no-behavior: rollout}
- [ ] 7.3 The operator runs the prune after 7 days. Verify the platform host's tenants usage dropped by the moved bytes. {no-behavior: operator step}

## 8. Gates

- [ ] 8.1 Run `mix precommit`, `mix openspec.check` and `openspec validate keep-a-sandboxs-workspace-on-its-gateway --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
