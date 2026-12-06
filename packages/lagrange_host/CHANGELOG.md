# Changelog

## Unreleased

- A fleet file may name its git primary, `primary:` (a loop row; else the first loop row is it). Each product's forward chain starts there; every other holder's mirror is a forward target that holds `lagrange-forward-target` and refuses a push unless its `lagrange-forward` push option names a host forwarding to it, naming the primary's url instead. Fleet forwards carry that option, every mirror sets `receive.advertisePushOptions`, a row's own `forward:` to a fleet host is refused, and the train runs on the primary alone, its units removed elsewhere. `mix host.fleet primary NAME` hands every head and tag of the old primary to NAME (none forced, a non-fast-forward stops it with the fleet unchanged), writes `primary: NAME`, swaps a check NAME's role with the old primary's, and converges the old primary, NAME, then the hosts sharing their products (`deployment/FR-2042` to `FR-2045`). A target's guard arms when a listed forwarder first sends the option (`lagrange-forward-armed` in its mirror) and admits a push without it, with a warning, until then; a forward to a mirror without push options is sent again without one, so fleet hosts converge in any order (`deployment/FR-2047`). Converge every fleet host to apply it.

- `lagrange-lane-gate` admits a claim by CPU pressure and free memory (`deployment/FR-1586`): while `/proc/pressure/cpu` is readable, a claim is refused with `cpu pressure P at or over the bound B (some avg60); the host is busy` while `some avg60` is at or over `LANE_GATE_CPU_PRESSURE` (20), and the idle floor and the load ceiling no longer apply; while `/proc/meminfo` is readable, it is refused when `MemAvailable` less the growth still due of the admitted runs (each one's expected peak less its unit's `MemoryCurrent`) is under the run's expected peak plus `LANE_GATE_MEM_RESERVE_MB` (4096). The expected peak is the largest `peak_mb` of the last five rows of the repository and gate in `runs.tsv`, else `LANE_GATE_PEAK_MB_LIGHT` (6144) or `LANE_GATE_PEAK_MB_HEAVY` (8192). The `loop_host` role renders the four into every lane-gate env file from `lagrange_loop_lane_gate_cpu_pressure` (20, a number over 0 and at most 100), `lagrange_loop_lane_gate_peak_mb_light` (6144), `lagrange_loop_lane_gate_peak_mb_heavy` (8192) and `lagrange_loop_lane_gate_mem_reserve_mb` (4096), whole numbers over 0, and fails the play on a value out of range, naming it (`deployment/FR-1587`). Converge the loop and check hosts to apply it.

- Every lane-gate row's settings carry `GATEHOUSE_DB_CONNECTIONS`, the seat's share of the loop cluster's connections, and pass it to the run's unit through `LANE_GATE_ENV`: `lagrange_loop_lane_gate_db_connections` when set, else `max_connections` less the reserve, the loop database's limit and the stagings' pools, over the host's lane-gate seats (at least the heavy runs). A row whose `env` names the variable keeps its own. A computed share under one gate's need is refused at load beside the cluster budget, naming every figure (`deployment/FR-581`, `LagrangeHost.LoopConnections.gate_share/2`). Converge the loop host to apply it.
- `lagrange_loop_volume: true` puts the loop root's `_loop` on a sparse XFS image made with `mkfs.xfs -m reflink=1` at `lagrange_storage_dir/loop.img`, mounted by an fstab line at `lagrange_storage_dir/loop-volume`, so the loop's `cp --reflink=auto` build clones are copy-on-write on a host whose root filesystem is ext4. `lagrange_loop_volume_gb` sizes it; empty, 60% of the free space at creation, at most 500 G, and an existing image keeps its size. An existing image is never formatted again. Each directory of `_loop` but `slots`, and each pool under `_loop/slots`, moves onto it on its own with `rsync -aHAX` once no process has its cwd, root, an open file or a mapping under it and the volume has room for it, then is bind-mounted back at its path with an fstab line; a piece in use or too large stays, the converge names it and stays green, and a later converge moves it. Bind mounts of one XFS filesystem clone across each other (kernel 5.18 and later) but cannot hard-link or rename across each other, so once every piece has moved the volume's root is bind-mounted at `_loop` itself and the pieces' fstab lines give way to that one. Check mode lists what a converge would move. The `storage` role's image tasks take `fstype`, `mkfs`, `sparse` and `group`, ext4 as before by default. Off by default; converge the loop host with `--tags loop_volume` to apply it.

- Each loop account gets a nightly `lagrange-deps-drift` timer (`lagrange_loop_deps_drift_schedule`, default `*-*-* 02:00:00`): for every repository marked prepush it runs `lagrange-prepush REPO main TIP --deps-drift`, which runs `mix lagrange.loop deps_drift --remote origin` in a local seat clone at the mirror's main tip, under its own key and with no verdict row. Retiring an account stops the timer. Converge the loop host to install it (`deployment/FR-431`).

- Every `include_tasks` and `include_role` of the shipped roles sets `apply: tags:` with its role's tag, so a converge under a role's tag (`--tags loop_host`, `--tags accounts`, ...) runs the tasks an include loads; until now they were skipped, the steward's checkout among them. `LagrangeHost.Playbook.untagged_includes/1` names an include that does not (`deployment/FR-444`). With the steward enabled, a converge whose tag selection skipped the steward's tasks and left no checkout fails, naming the checkout and the tags (`deployment/FR-445`). Converge the loop host once with `--tags loop_host` to make what the skipped tasks left out.

- A loop host may declare the canary products it builds in `lagrange_loop_canary_products`, a list of names: the role writes `PREPUSH_CANARY_PRODUCTS` into `prepush.env` and `lagrange-prepush` runs the gate with `LAGRANGE_CANARY_PRODUCTS`, so the canary builds only those git products and names the others as checked elsewhere. Unset, every product is built as before; a value that is not a list of names is refused. Converge the loop host to apply it (`deployment/FR-413`).
- On a host whose `lagrange_loop_host_kind` is `check`, the `loop_host` role writes `lagrange-filler.slice` (`CPUWeight=10`, `IOWeight=10`, `MemoryHigh` `lagrange_loop_filler_memory_high` 25%, `MemoryMax` `lagrange_loop_filler_memory_max` 30%), `~/.config/lagrange/filler.env` and an enabled `lagrange-filler.timer` every 5 minutes running `lagrange-filler`. It starts at most one unit of the slice with `Nice=19`: the warm build `lagrange-lane-gate REPO warm` of a row whose branch moved past its warm clone, else the whole proof `lagrange-green` of a main without a whole verdict, else `mix gatehouse.flake FILE --repeat 5` (`lagrange_loop_filler_repeat`) in the warm clone for a test file changed on the branch in the last 24 hours. It starts nothing while a filler unit runs, while CPU pressure `some avg60` is at or over `LANE_GATE_CPU_PRESSURE` (20), while `MemAvailable` is under `LANE_GATE_PEAK_MB_HEAVY` plus `LANE_GATE_MEM_RESERVE_MB` (8192 + 4096 MB), or while a lane-gate claim waited within `lagrange_loop_filler_calm_s` (300), and says which bound held it. A loop host gets neither and a former check host's files are removed. Converge the check host to apply it (`deployment/FR-1589`).

- On a check host, a lane-gate claim refused for a host reason (a line ending `the host is busy`) writes its time to `filler.waited`, stops the filler unit `filler.unit` names when the reason is memory or freezes `lagrange-filler.slice` otherwise, and judges the claim again each second for `LANE_GATE_FILLER_WAIT_S` (10) before it exits 75; a claim refused for its seats leaves the filler alone, and `lagrange-filler` thaws the slice once no claim waited for the calm. Converge the check host to apply it (`deployment/FR-1590`).
- Depends on `lagrange_boundary` (compile time only): the package's boundary is `use Lagrange.Boundary`, whose exports are its modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`).
- `lagrange-status` and `mix host.status` report a `wakes` item: the wake p50 and p95 of the last 7 days that the serving release records, `warn` when the p95 is over the 25 s bound, asked through the new `host-health.sh wakes` (`Lagrange.Hosting.Wakes`); a release without the hosting extension adds no item, and one that cannot be asked warns (`sandbox/FR-333`). `LAGRANGE_HEALTH` and `LAGRANGE_STATUS_WAKES_SECONDS` (30) override the script and its wait. Converge the host to apply it.
- The `mail` role, gated by `lagrange_mail: true`, installs a send-only Postfix relay on loopback submission with a SASL login per product row with a `mail_domain`, restricted to that domain, and an OpenDKIM signer with a key per domain, each password and key generated once into `/etc/<product>/secrets/`. The platform role writes `LAGRANGE_MAIL_RELAY_HOST`, `_PORT`, `_USERNAME` and `_PASSWORD` into the release environment of a product the role serves. Alerting watches the two units and raises `mail-deferred` for mail deferred past `lagrange_mail_deferred_age`. `mix host.mail_records` prints and checks the SPF, DKIM, DMARC and reverse records each domain needs. Converge the host with `lagrange_mail: true` to apply it (`deployment/FR-364`, `deployment/FR-365`).
- `mix host.deploy` merges the commit the host serves into HEAD when HEAD lacks it, fetched from the deploy remote's `refs/deployed/<host>` (`deployment/FR-1942`); a conflict or an unknown serving commit refuses before the push, and `--replaces SHA` naming the serving commit deploys HEAD without it. After a cutover it pushes the deployed commit to that ref (`FR-1943`), and it ends, as `mix host.status` does, with a `warn trunk` item naming the live commits the deploy remote's default branch lacks (`FR-1944`). The default branch check reads the remote `deploy_remote` in `ops/host.exs` names, `origin` by default (`FR-312`): a product whose trunk is a CI mirror sets it.

- `release.sh` keeps no release directory the `current`, `previous`, `previous-2` and slot links do not name (`LAGRANGE_KEEP_RELEASES` and `LAGRANGE_KEEP_STAGED` default to 0, were 5), and the base role caps the files rsyslog writes beside the journal at 100M with four compressed rotations (`/etc/logrotate.d/rsyslog`). Converge the host to apply the log cap.

- The published-site check of `mix host.deploy` and `mix host.sites` follows a redirect to the same host (at most 3 hops) and retries through its wait when the redirect does not end; a redirect to another host still fails.

- The Garage unit runs with `RUST_LOG=warn`: at the default level Garage logged every S3 request, about four fifths of a platform host's syslog.

- The `loop_host` role installs `lagrange-deps-refresh MIRROR PREPUSH_HELPER [REPO]` and, per account with a row marked prepush, a weekly `lagrange-deps-refresh` user service and timer at `lagrange_loop_deps_refresh_schedule` (`Sun *-*-* 03:30:00`). In a clone of the mirror's main it runs `mix deps.update --all` beside each tracked `mix.lock` and `npm update` beside each tracked `package-lock.json`, commits the moved locks as one commit and proves it on `deps/refresh-YYYY-MM-DD` with the prepush helper: green with main unmoved moves main to it, else the branch stays and names the red or the moved main; nothing moved writes `unchanged` and proves nothing. The outcome goes to `MIRROR/lagrange-deps-refresh` and one `deps-refresh` verdict row. Converge the loop host to apply it (`deployment/FR-1498`).
- `lagrange-lane-gate REPO cancel ID` cancels the heavy tickets a detached run's log names, gives the run 30 s to end, then stops its unit, and prints its state line; `heavy cancel` is among the heavy questions another seat may ask (`testing/FR-1502`). Converge the loop host to apply it.
- `lagrange-lane-gate REPO GATE --detach` no longer refuses a run when every seat is held or the load is over the ceiling: the run waits in REPO's queue in arrival order and the call prints `lane-gate: run ID of REPO queued N` and exits 0; a second detach of a queued tree gets that run's id, and an attached entry claims only with the queue empty (`deployment/FR-533`). `status ID` and `attach ID` show `queued N`, `cancel ID` removes a queued run or stops a running one, a run queued past `lagrange_loop_lane_gate_max_queue_seconds` (3600, `LANE_GATE_MAX_QUEUE_S`) expires with 75, and `heavy status` lists the queue (`deployment/FR-534`). Each entry ends a gate VM of the account outside every unit whose starter is gone once it is older than the heavy wall time, logged in `lane-gate-REPO.log`, and `heavy status` lists such VMs (`deployment/FR-535`). Converge the loop host to apply it.
- `lagrange-lane-gate REPO prepush --wait` (or `step:NAME`) waits in the heavy queue instead of exiting 75 for the load, its wall time counted from `heavy run ID: running`, which `mix gatehouse.heavy` now prints at admission, and its wait bounded by `LANE_GATE_LOAD_WAIT_S` (7200) (`deployment/FR-560`). A lane-gate run the entry stops cancels its heavy run and stops `gatehouse-heavy-ID` before its seat is freed, and each claim reaps heavy units of ended lane-gate runs into `lane-gate-REPO.log`; `LANE_GATE_STOP_HEAVY=0` keeps the old end (`deployment/FR-561`).
- One fleet file (`fleet:` in `ops/host.exs`) describes every host: name, `ssh`, role `:loop` or `:check`, products, `dir`, host and fleet keys. `mix host.converge` derives from it each mirror's forward along a product's hosts in row order, a key `/etc/lagrange/fleet.key` per host, the authorized block (`restrict` on a check host, git-shell on a loop host), the peers' known hosts and ssh config, and `/etc/lagrange/heavy-seats.exs`; it refuses `lagrange_loop_check_hosts` beside a fleet. `mix host.fleet add` adds a host and converges it and the hosts sharing its products. Converge each host of the fleet to apply it (`deployment/FR-478` to `FR-481`).
- A fleet's `workstations` rows (`name`, public `key`) are authorized with `restrict` on every check host, and `mix host.fleet seats` writes `$XDG_CONFIG_HOME/lagrange/heavy-seats.exs` (else `~/.config/...`) naming each check host as a seat of each product it holds (`deployment/FR-484`).
- `lagrange-lane-gate` compares a `prepush` or `step:NAME` claim's load with its ceiling by the five-minute figure, the second field of `/proc/loadavg`; a `precommit` keeps the one-minute figure for its idle-core floor. While a heavy run of the account's queues is aged (`queue-*/aged.json` refreshed within 60 s) and another lane-gate seat of the repository is held, a `precommit` exits 75 with `heavy run ID has waited S s on the load; new precommits wait`. Converge the loop host to apply it (`deployment/FR-449`).
- A lane-gate run ends when its last client hangs up. The unit writes the seat's run log, which `lagrange-lane-gate` copies to its client; the entry watches the SSH session that started it and, once the run has had no client for `lagrange_loop_lane_gate_orphan_seconds` (300), stops the unit, frees the seat and exits 129, keeping `lane-gate-REPO-N.last.log` (`deployment/FR-446`). A bundle of a tree and gate already running joins that run with ", attached" on the seat line and exits as it exits (`deployment/FR-447`). A run has a wall time, `lagrange_loop_lane_gate_max_seconds` (`precommit: 3600`, `heavy: 14400`): past it the entry stops the run and exits 124, and the unit carries `RuntimeMaxSec` of the wall time plus 300 s. A claim frees a seat whose live holder is stale by SIGTERM (`deployment/FR-448`). Converge the loop host to apply it.

- A roles manifest may name `packages:`, the apt packages its extension, library or product needs on a loop host. The loop play merges the manifests' lists, the kernel's first and each package once, into `lagrange_base_extra_packages`, and the base role installs that list plus `lagrange_base_host_packages`, which an inventory sets in `group_vars` and no play sets. List variables follow one pattern: platform default + extension part + host part, merged, never replaced. Converge the loop host to apply it (`deployment/FR-405`).
- The `loop_host` role installs `lagrange-lane-gate` and, for every row marked prepush (or with `lane_gate: true`, unless `lane_gate: false`), `lagrange_loop_lane_gate_seats` (2) clones under `~/lane-gate` and `lane-gate-REPO.env`. `ssh HOST lagrange-lane-gate REPO < BUNDLE` runs `mix precommit` on the bundled tree in `lagrange-runs.slice` with `GATEHOUSE_LOCAL_ONLY=1`, streams it and exits with its status; it exits 75 when every seat is held or the idle cores (cores less the one-minute load) are below `lagrange_loop_lane_gate_floor` (4), and refuses a bundle over a commit the mirror does not hold. Converge the loop host to apply it (`deployment/FR-370`).
- `mix host.deploy` requests the published hostnames after its cutover and fails on an answer other than 2xx, the starting page or the not-published page, which warns (`deployment/FR-311`, `published_sample` in `ops/host.exs`), and refuses a HEAD `origin`'s default branch lacks unless `--allow-unmerged` (`FR-312`). `mix host.eval` evaluates an `.exs` in the serving release through the new `priv/bin/host-eval.sh`, sending the code on stdin (`FR-313`); `LagrangeHost.Remote.run/5` takes `:stdin`. `mix host.sites [--wake]` requests and wakes the published sites in batches (`FR-314`). The health answer needs `Lagrange.Hosting.PublishedHosts` in the release: deploy the product on this Lagrange.
- `mix host.deploy` appends one `host` row to the lessons journal when a deploy
  fails, degrades or meets a health finding, where Gatehouse is loaded and the
  product commits `openspec/lessons.tsv` (`verification/FR-1014`).
- The `loop_host` role writes `PREPUSH_MIRRORS` (`lagrange_loop_mirror_root`) into an account's `prepush.env`, and `lagrange-prepush` sets `LAGRANGE_CANARY_MIRRORS` for the run, so the canary fetches a product the host mirrors from `<mirror root>/<product>.git` instead of its GitHub address. Converge the loop host to apply it (`testing/FR-923`).
- `LagrangeHost.Molecule.run/4` starts a scenario whose `molecule.yml` says `smoke: true` on the bare image and every other on the baked one, whose `pkgs` stage installs `priv/molecule/packages.list`. Each tag is `lagrange-molecule-host:<stage>-<digest>` of the Dockerfile, the list and the key, so a changed input builds once. A role declares what it installs from the Ubuntu archive as `lagrange_<role>_packages`; `mix host.image_packages` writes the list and `--check` fails on drift (`testing/FR-1090`).
- A roles manifest declares deploy steps (`deploy: [after_build: …, before_cutover: …]`) and host commands (`deploy: [commands: %{name => script}]`); the generated playbook carries them, `deploy.sh` runs the steps under the deploy lock and `mix host.run NAME` runs a command as root on the host (`deployment/FR-273`–`FR-275`). `mix host.gateway` is `mix host.run gateway`. The log window reads the units the registered manifests declare (`FR-276`). Regenerate the playbook (`mix lagrange.host.playbook`) at the pin, or the steps and commands are missing.
- The gateway scripts (`gateway.sh`, `gateway-switch.sh`), the gateway build and the wire check before a cutover leave this package for `lagrange_hosting`'s deploy steps; `release.sh activate` and `rollback` no longer compare wire versions themselves.
- `LagrangeHost.LocalPlay.cmd/2` is how a test runs Ansible on the machine that runs the suite: it refuses `become` and a working directory that is not scratch.
- The `base` role installs `inotify-tools`, so a file watcher on the host finds `inotifywait` instead of logging an error each time it starts (`deployment/FR-033`).
- `mix host.rehearse FIXTURE` takes the machine's heavy-run turn when Gatehouse is loaded, so a release build waits for a prepush and a prepush names the rehearsal it waits for (`testing/FR-1008`).
### Breaking

- `lagrange_host/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `LagrangeHost.DockerDisk` is gone. `LagrangeHost.Molecule.run/4` takes its turn through `Gatehouse.HeavyRun` where Gatehouse is loaded; another caller wraps its work in `Gatehouse.HeavyRun.turn/2`.

### Changed

- `release.sh build` writes `GATEWAY_WIRE` into each product release and gateway release it builds, the gateway wire versions read from that release's own ex_sandbox. While `ex-sandbox-gateway.service` is active, `activate` and `rollback` switch nothing onto a release that shares no wire version with the running gateway, and exit naming both and `mix host.gateway`. A release built earlier records nothing and reads as speaking 2 and 1. So the gateway step goes before the product deploy that needs it, and a product rollback before a gateway rollback (`deployment/FR-222`).
- `<product>-descriptors` counts each release slot, `<product>@<slot>.service`, beside the units in `lagrange_descriptor_units`. `mix host.probe` fails when a slot holds 80% of its soft open-files limit, and the host alert warns at 50% and turns critical at 80% for it. A host gets it at its next converge (`deployment/FR-220`).
- `lagrange-status` prints a `gateway` item, the state and restart count of the unit `lagrange_gateway_unit` names, and fails when it is not active or not installed; `lagrange-status gateway` prints that item alone. `mix host.status` and `mix host.probe` report it, with `mix host.logs` of the unit as the next step. A host without `lagrange-status` now reads as `fail lagrange-status /usr/local/bin/lagrange-status is not on the host`, next `mix host.converge`, in both tasks, instead of "the status command exited 1". A host gets the item at its next converge (`deployment/FR-219`).
- A storage image's fstab line asks for no fsck pass, so systemd's fstab generator stops warning that `tenants.img`, `sandboxes.img` and `snapshots.img` are not devices. The line is written before the mount, so a host that has the old line gets it corrected at its next converge without a remount.
- The product slice and the sandbox slice drop `Delegate=`, which systemd ignores on a slice and warned about at every reload. Nothing loses a controller: the sandbox scopes take theirs from the user manager's delegation, as before. A host gets the new units at its next converge.
- The base role masks `fwupd-refresh.timer` and `fwupd-refresh.service` with `fwupd.service`, so the timer no longer fires a refresh that fails against its masked daemon. A converge clears the failed state of a masked daemon that failed before its mask or that its stop left failed, as the timer is, and its read-back fails while one still shows as failed. `mix host.status` and `mix host.deploy` stop reporting `units failed: fwupd-refresh.service` after the next converge.
- `mix host.probe` reports the descriptor headroom of each active unit in `lagrange_descriptor_units`, read by the new `/usr/local/bin/<product>-descriptors`, and fails when one holds 80% of its soft open-files limit or more. The host alert warns at 50% and turns critical at 80%; the watch unit records the counts as root before each check. A host gets both at its next converge, and until then the probe warns that the reader did not run (`deployment/FR-213`).
- A converge removes each name the product's epmd holds for a node that is gone: a name whose port has no listener loses its peerless loopback epmd connection to `ss -K`. A running node's connection, and any connection from off loopback, is never touched. The task reports `changed` only for a removal, and `--check` names the pending ones. On a kernel without `CONFIG_INET_DIAG_DESTROY` it reports the stale names and kills nothing. The `epmd_names` tag runs it alone (`deployment/FR-217`).
- A release slot unit sets `LimitNOFILE=65536`, the sandbox gateway's value, instead of systemd's soft 1024 (`deployment/FR-216`). A slot takes it when it next restarts after a converge.
- `mix host.gateway` switches the host's sandbox gateway to the build's locked ex_sandbox and relaunches the running sandboxes through it, and `mix host.probe --capabilities` prints the capability table the serving account sees (`deployment/FR-233`). Both run `priv/bin/gateway-switch.sh` and `priv/bin/probe-capabilities.sh` from the build's framework checkout, so a product's `ops/host/deploy.sh --gateway` and `ops/host/probe.sh` are unneeded and go at its next pin.
- A restore drill no longer fires `fail-files-snapshot`. The hourly files snapshot only backs up; `forget` moves to the weekly `files-prune`, which applies the same retention before it prunes. Every restic step that takes a lock waits for it up to `lagrange_backup_restic_lock_wait` (6h), and a lock still held then fails the unit. `files-prune` signals as `files-prune`, so an hourly `ok` no longer clears its failure. Needs restic 0.16 or newer, which Ubuntu 24.04's package is.
- The restore drill compares permanent tables only. A physical restore empties every unlogged table, so a row in one, such as `oban_peers` on any Oban product, no longer fails the drill.
- `:integration_docker` tests run only when asked for or in the push gate's tier (`testing/FR-936`).
- A row of `lagrange_generated_secrets` marked `irreplaceable: true` is no longer generated once the release environment exists: a converge stops before generating anything, after renamed files are adopted, names each secret, and points at the escrow and the restore page. A fresh host still generates, and a restore or `--check` does not refuse. A product must mark its own rows: until it does, nothing changes for it (`deployment/FR-212`).
- A converge refuses to generate a backup passphrase where the file that carries it exists: `pgbackrest.conf` for `PGBACKREST_CIPHER_PASS`, the restic environment for `RESTIC_PASSWORD`, the rclone environment for `RCLONE_CRYPT_PASSWORD` and `RCLONE_CRYPT_SALT`. It stops before any secret is generated or any of those files rewritten, names each, and points at the escrow and the restore page. A fresh host still generates, and `--check` does not refuse (`deployment/FR-211`).
- A restore refuses to generate a backup passphrase. It fails naming each of `PGBACKREST_CIPHER_PASS`, `RESTIC_PASSWORD`, `RCLONE_CRYPT_PASSWORD` and `RCLONE_CRYPT_SALT` that is missing, before any backup secret is written (`deployment/FR-201`).
- `mix host.deploy` separates the cutover from the checks after it: a failed cutover exits 1, and a good cutover whose later check failed exits 3 and warns not to deploy again. Both stay non-zero (`deployment/FR-200`).
- `mix host.escrow_init` creates a product's operator and recovery age keys at mode 0600 outside the repository and writes `.sops.yaml`. It refuses over what exists and prints no private key (`deployment/FR-149`). The `escrow` role creates `ops/secrets` itself.
- The `escrow` tag captures each name in `lagrange_operator_settings` that the release environment sets, encrypted, so a restore on a new host keeps a setting no converge can regenerate. Its read-back checks that every value under `secrets` is ciphertext (`deployment/FR-148`).
- A converge that rewrites the release environment keeps the replaced file at `/etc/<product>/<product>.env.previous`, with its mode and owner. The first converge that changes nothing, once the file holds no rename overlap, removes it (`deployment/FR-146`).
- `release.sh activate` dumps the product's database through `<product>-backup-before-setup.service` before setup. A failed dump stops the deploy with the old release serving; with backups off the backups role removes the unit, and the deploy says it took none. The cutover sudoers gains a line, so converge before deploying this release (`deployment/FR-145`).
- An in-place restore refuses while any product's slot or single unit is not stopped, naming the unit. `lagrange_backup_platform_units` replaces `lagrange_backup_platform_unit` (`deployment/FR-147`).
- `mix host.converge --check` exits non-zero when a read-back really failed or a refusal stopped it, and warns of what it could not prove (`deployment/FR-197`). It names every rename conflict at once and each release-environment name a converge would change, with what decides it and no value (`deployment/FR-198`). `mix host.converge --check -- --tags release_env` asks that, and that tag without `--check` also generates secrets, sets the platform database roles and stops an epmd off loopback.
- `mix host.status` reports the product's ready unit (`deployment/FR-198`). A host gets it at its next converge.
- A check on a fresh host no longer waits forever on an empty crypt secret in `backups` (`deployment/FR-197`).
- A variable two `roles.exs` manifests set is written once to `extensions.yml`, the later manifest winning, and `Playbook.derive/7` takes the values the name table decides (`deployment/FR-199`).
- `mix host.converge --check` runs past `confinement` on a host with no serving account yet (`deployment/FR-096`). `mix host.rehearse` runs Molecule on the `ansible-core` that `tools.pin` holds (`deployment/FR-096`).
- Platform settings are named `LAGRANGE_*`, and `mix lagrange.host.playbook` writes the name table's rows. A release reads both names for one deploy; the next converge drops the old (`deployment/FR-099`, `platform/FR-087`).
- Readiness and the Caddy reload guard ask `/_lagrange/serving`; the old path is still asked until 2026-12-31 (`deployment/FR-121`).
- `mix services.outdated` names each `LAGRANGE_*` pin behind
  a newer patch of its series and prints the lines to paste. It reads the
  framework's `services.env` with the product's merged over it, or one file with
  `--pin`, and compares only the pins it finds. A tag without a version is
  compared by digest. A file with no `LAGRANGE_*` pin is refused.
- `host.converge` reaches the hosts through a SOCKS5 proxy named by
  `LAGRANGE_HOST_PROXY` or `LAGRANGE_HOST_PROXY_FILE`, with a control path
  directory per proxy.
- `platform`: with `PLATFORM_DB_MIGRATOR_PASSWORD` set, the release setup units
  migrate as the migrator role: `migrator.env` now sets a URL-encoded
  `DATABASE_URL`, which the product's runtime reads, instead of
  `AXONN_DB_USER` and `AXONN_DB_PASSWORD`, which nothing read. Handing an
  existing database to the migrator no longer takes `CONNECT` from the app
  role, and moves the app role's functions, types and extensions along with
  its tables. A manual `Release.rollback` needs the same `DATABASE_URL`.
- `platform`: a failed write of the release environment says why without
  printing a value: the template is rendered again with every secret and
  existing value empty, and a failure only the real values cause reports its
  error type alone. The tasks that read the existing file carry `no_log`, so
  `-v` no longer prints its values.
- The alerting role names its secrets `LAGRANGE_ALERT_TELEGRAM_TOKEN`,
  `LAGRANGE_ALERT_TELEGRAM_CHAT_ID`, `LAGRANGE_HEALTHCHECKS_PING_KEY` and
  `LAGRANGE_HEALTHCHECKS_API_KEY`. A file or escrow key under an `AXONN_` name
  is not read: a converge stops on such a file and names the rename, and the
  Healthchecks.io task stops on an escrow without the new key. The operator
  renames each once.
- `bootstrap.sh` ships the framework's `services.env` at
  `deps/lagrange/services.env` and the product's at `services.env`, and runs
  the playbook with `lagrange_repo_root` and `LAGRANGE_REPO_ROOT` set to the
  shipped directory, so the generated `lagrange_pin` resolves on a fresh host.
- `bootstrap.sh` runs the playbook on the host from its directory with
  `--limit NAME --connection=local` (`--limit`, default `platform`), so the
  inventory applies, and stops before the apply unless the play matches exactly
  one host.
- The generated `lagrange_pin` reads a `services.env` line with trailing
  blanks as the framework's readers do; `LagrangeHost.Playbook.pin_line/0`
  is the one pattern (`deployment/FR-053`).
- `pg-upgrade.sh` converges on the host from the release's playbook directory
  with `--limit <host> --connection=local`, so its inventory and group_vars
  apply, and stops before touching a cluster unless the play matches exactly
  one host; `mix host.pg_upgrade` passes `--limit` with the inventory host.
- `release.sh build` ships the framework's `services.env` at
  `deps/lagrange/services.env` and the product's at `services.env`, where the
  generated group_vars read them.
- The generated playbook's pre_tasks pass `apply: {tags: [always]}`, so the old
  names, the preflight and the version detection run on a `--tags` run.
- The deploy marker defaults to `/run/<product>-deploy/<product>/active`, which
  the alerting role creates for every product; a marker that cannot be written
  is named and the deploy goes on. `product-alert` reads
  `/run/*-deploy/*/active`.
- The generated `extensions.yml` sets `lagrange_pin` and one `lagrange_<pin>`
  per framework pin, from the framework's `services.env` with the product's
  merged over it; `host.converge` exports `LAGRANGE_SERVICES_FILE`
  (`deployment/FR-053`).
- `release.sh build` ships the `priv` of every package with Ansible roles at
  `packages/<package>/priv` (`deployment/FR-083`).
- `pg-upgrade.sh` refuses a playbook that is not installed before it changes
  anything (`deployment/FR-095`).

### Breaking

- `LagrangeHost.Proxy` `env/0`, `env/1`, `target/0` and `target/1` are internal;
  they were public only between commits of this unreleased version.
- The framework-owned `axonn` names are `lagrange` names (`deployment/FR-099`).
  Until 2026-12-31 an inventory, host script or `services.env` under the old
  names still works, with one line naming the new ones; `mix lagrange.upgrade`
  rewrites the product's copy (`platform/FR-080`).

  | Old | New | Owner |
  |---|---|---|
  | `axonn_*` inventory and role variables | `lagrange_*` | framework |
  | `axonn_slot_table` | `lagrange_default_slot_table` | framework |
  | `AXONN_<x>` host script variables (`ROOT`, `RELEASE`, `PRODUCT_ENV`, `PLAYBOOK`, `DEPLOY_*`, `KEEP_*`, `READY_*`, `*_USER`, `*_HOME`, ...) | `LAGRANGE_<x>` | framework |
  | `AXONN_<pin>` in `services.env` | `LAGRANGE_<pin>` | framework |
  | `AXONN_RELEASE_COMMIT` | `LAGRANGE_RELEASE_COMMIT` (both exported) | framework |
  | `AXONN_ASK_*`, `AXONN_*_UPSTREAM`, `AXONN_TLS_ISSUER`, `AXONN_BASE_DOMAIN` in `caddy.env` | `LAGRANGE_*` (both written) | framework |
  | `AXONN_TEST_*`, `AXONN_OBJECTS_*` in package test configs | `LAGRANGE_*`, read first | framework |
  | `/run/axonn-deploy`, `axonn.slice`, `axonn-build.slice`, `axonn-probe@`, the `axonn-deploy` log tag, `Axonn.Release.setup()` | from `lagrange_product`: `<product>-deploy`, `<product>.slice`, `<product>-probe@`, `<Product>.Release` (`lagrange_release_module`) | product |
  | `/var/backups/axonn/postgres`, `~/.local/state/axonn`, `axonn-molecule-host` | `/var/backups/lagrange/postgres`, `~/.local/state/lagrange`, `lagrange-molecule-host` | framework |
  | `__axonn_*` example hooks, `window.__axonn*` | `__lagrange_*`, `window.__lagrange*` | framework |

  Unchanged: `AXONN_DB_*`, `AXONN_AI_*`, `AXONN_SECRET_KEY_BASE`,
  `AXONN_PREVIEW_FRAME_ANCESTORS`, the persisted and cross-boundary names
  `ops/baselines/old_names.tsv` lists, and the escrow keys.
