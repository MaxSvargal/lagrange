## Why

The owner, on 2026-11-07: "Automate server setup with the platform; we
must not run into such problems in the future, it should be simple. Why
not use Ansible?"

The dev server `130.17.17.61` (Ubuntu 24.04, accounts `dev1` and `dev2`
in group `resher`) was made ready for coding loops by three hand-written
scripts outside any repository (`bootstrap.sh`, `loop-start.sh`,
`pg18-switch.sh`) and by hand steps RESHER's
`docs/agents/dev-server.md` records. Each failure below cost a run or a
person's evening, and none would have happened under a converged,
read-back role:

- The scripts' inotify check tested the wrong thing, so the host looked
  ready while a file watcher could not start.
- `git` refused the shared mirrors under `/srv/git` as dubious ownership
  for the second account until a person set `safe.directory` by hand.
- `apt` installed PostgreSQL 18 without creating a cluster. Stopping the
  17 cluster then left nothing on 5432, and `mix lagrange.loop setup`
  broke. A person fixed it with `pg_createcluster 18 main` on 5432,
  moved 17 to 5433 and recreated the roles.
- The first prepush on the server failed after 2142 s on tools nobody
  had installed: no `uv` (so `ansible_lint`, and `host.converge
  --dry-run` inside "packages compile alone", died with `:enoent` on
  `uvx`) and no `openspec` CLI. A person then installed uv 0.10.9, node
  22.23.4 and `@fission-ai/openspec` 1.11.0 by hand, versions that
  `mise.toml` does not pin, so the server and a Mac can drift again.
- The next full server prepush (`lane/land-2` at `d59970270`) failed the
  `lagrange_loop` suite: the test configs default to `postgres:postgres`
  over TCP, while the server's PostgreSQL 18 roles `dev1` and `dev2` use
  peer authentication over the socket. Nothing told the suites how this
  host's accounts reach a test database. The answer is not a URL: tests
  take their services from the test kit's containers
  (`run-every-gate-in-one-reference-environment`, `testing/FR-1107`), so
  the host owes only a Docker engine each account can reach without root
  (SCR-001): a rootless one per account, not the group `docker`, which
  is root-equivalent.

`lagrange_host` already converges production hosts with idempotent,
read-back Ansible roles (`base`, `toolchain`, `access`, `databases`,
`confinement`). A loop host needs a few more pieces and one entry point,
not a fourth script.

## What Changes

- **A loop host is one declaration and one command**
  (`deployment/FR-247`). `ops/host.exs` with `kind: :loop_host` and an
  inventory of loop accounts and repositories; `mix host.converge` runs
  the `loop` play, which composes the kernel's roles and one new role,
  `loop_host`. A second converge changes nothing. A row that holds a
  credential is refused before anything runs.
- **The host's tools are the repository's pins** (`deployment/FR-248`).
  `mise.toml` gains `uv` and `npm:@fission-ai/openspec`; the toolchain
  role installs every tool the file names at its version and links the
  executables into `/usr/local/bin`, so every account and every
  non-interactive SSH command sees the same versions a Mac's `mise
  install` gives. `tmux` and `inotify-tools` join the loop play's
  packages.
- **The loop database survives a PostgreSQL major change**
  (`deployment/FR-249`). The cluster on the loop port runs the pinned
  major; it is created when the package left none, adopted by port when
  it exists, and upgraded with the old cluster kept, stopped and not
  started at boot. Each account gets its own role and loop database
  over peer authentication on the local socket, so no password exists.
- **Each account runs the test kit's containers, and the host names no
  test server** (`deployment/FR-252`). The converge gives every loop
  account its own rootless Docker engine (packages, subordinate id
  ranges, a user unit with lingering, `docker_host` in the host profile)
  and puts no account in the group `docker`; it exports no
  `LAGRANGE_TEST_DATABASE_URL` and creates no test database, role or
  cluster. Test services come only from `lagrange-test-pg` and
  `lagrange-test-garage`.
- **bwrap can create a user namespace for every loop account**
  (`deployment/FR-247`). Ubuntu 24.04 restricts unprivileged user
  namespaces; the loop play reuses `confinement`'s AppArmor profile for
  `/usr/bin/bwrap` and its per-account read-back, removes the hand-made
  `/etc/apparmor.d/bwrap` so exactly one profile grants `userns`, and
  never sets the sysctl to 0.
- **One shared mirror, one checkout per account** (`deployment/FR-250`).
  A bare mirror per repository under `/srv/git`, group-shared and listed
  in the system `safe.directory`; each account in the loop group, with
  lingering on, a clone that is never reset, a host profile
  (`coding-loop/FR-140`) written from its row, and `mix lagrange.loop
  setup` run when its inputs changed.
- **`mix host.probe --loop` names what a run would miss**
  (`deployment/FR-251`): each tool against its pin, the inotify limit,
  `bwrap`, the database, rootless Docker for the account, the mirror and
  the checkout per account, and whether the
  agent CLI is present and signed in, read from `claude auth status
  --json` alone. It installs nothing and reads no credential.
- **A gate names a missing tool before its first step**
  (`testing/FR-1106`). A step declares the executables it runs; a gate
  with a due step whose tool is not on `PATH` ends `environment`, kind
  `tool`, in seconds, naming the step, the tool and `mise install`.
- **A detached start checks its plan first and starts a line once**
  (`coding-loop/FR-219`). `mix lagrange.loop run CHANGE... --detach`
  runs the dry run in the foreground, refuses before it detaches, and
  reports a line that already runs instead of starting it twice. This is
  the platform form of `loop-start.sh`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-247` to `deployment/FR-252`.
- `testing`: adds `testing/FR-1106`.
- `coding-loop`: adds `coding-loop/FR-219`.

## Non-Goals

- Creating a person's account or SSH key. `add-a-person-to-the-host`
  (`deployment/FR-238`) owns accounts and keys; this change refuses an
  account row whose account does not exist and names that command.
- Installing the agent CLI or signing it in. The probe checks; signing
  in is the person's act (`claude auth login` as that account), and the
  converge never reads, writes or moves a credential.
- Starting a loop. The converge prepares; `coding-loop/FR-219` starts.
- The test database server, slices, quotas and per-tenant heavy-run
  turns of `budget-each-loops-machine-share` (`deployment/FR-241` to
  `FR-243`). A loop host built here is the machine those rows later
  divide.
- The firewall, fail2ban and the desktop (xrdp) the acceptance host
  already runs. The `loop` play leaves `ufw` and the desktop services
  alone; a loop host's firewall is a later change once `firewall` can
  render a host with no tenant rows.
- Any Docker setup that puts an account in the group `docker`, or runs
  one rootful daemon for all accounts. The group is root-equivalent; the
  owner chose a rootless engine per account (SCR-001, 2026-11-07).
- Changing the test kit. If rootless refuses a flag the kit passes,
  task 3.6 writes an SCR on `testing/FR-1107` and stops.
- Creating the accounts, as `bootstrap.sh` did. `deployment/FR-238` does.
- A product's own per-account environment, such as RESHER's
  `~/.resher_env`, and each account's git identity.

## Assumptions

- `host-owns-the-machine`'s `kind:` in `LagrangeHost.load/1` is on the
  base (it is in `lagrange_host` today); `kind: :loop_host` is a third
  value beside `:product` and `:host`.
- `coding-loop/FR-008` (`run --detach`, from
  `drive-a-loop-from-a-chat-within-limits`) lands before task 7;
  `coding-loop/FR-219` adds what happens before the detach.
- `run-every-gate-in-one-reference-environment` (`testing/FR-1107`,
  `gates/FR-015`; `draft/stability`) lands, so no suite reads a host
  database URL. SCR-001 records the conflict with this change's first
  `deployment/FR-252`.
- Ecto's URL parser passes `socket_dir` through as an option, so a
  profile's `database` can name the local socket with no password
  (task 3.3 checks it first and falls back as design D5 says).

## Impact

- `packages/lagrange_host`: `LagrangeHost.load/1` (`kind: :loop_host`),
  `LagrangeHost.Playbook` (a `loop` play, the toolchain pins from
  `mise.toml`), `priv/ansible/roles/roles.exs` (`loop:` list), the
  `toolchain`, `databases` and `confinement` roles (executable links
  found by `mise bin-paths`, adoption and upgrade by port, account roles,
  an account list and a foreign-profile read for the bwrap profile), a
  new `loop_host` role, `mix host.probe --loop`, a `loop_host` Molecule
  scenario.
- `packages/gatehouse`: `Gatehouse.Step` gains `tools:`, and the gate
  runner checks them before the first step.
- `packages/lagrange_loop`: `mix lagrange.loop run --detach` runs the
  dry run first and reports a running line; `HostProfile` gains
  `docker_host`, passed to loop processes as `DOCKER_HOST` (task 4.4;
  an SCR on `coding-loop/FR-140` if that block must change).
- The `loop` play adds Docker's apt repository and its pinned rootless
  packages, one user unit per account, and a `confinement` profile for
  `rootlesskit` if task 3.6 shows 24.04 restricts it.
- `mise.toml`: two pins. `ops/lib/gates.ex`: `tools:` on the steps that
  run `uvx` and `openspec`.
- The scratchpad scripts are retired once the acceptance host converges.

## Consumers

- RESHER: `docs/agents/dev-server.md` records today's hand setup of
  `130.17.17.61` (mise under `/opt/mise`, `/srv/git/resher.git`, the
  PostgreSQL role per account, `tmux` for the loop); its loops on `dev1`
  and `dev2` run on the converged host and its doc shrinks to the
  command.
- Lagrange: its own loops on the same host read the same pins from this
  repository's `mise.toml`, so a server prepush runs the tools a Mac
  runs.

Cost: one role (`loop_host`), one play and one `kind`, a pin reader, a
`--loop` probe mode, three small reuse edits in `confinement` (an account
list, a foreign-profile read, a reload), one `Gatehouse.Step` field, two
Molecule scenarios.
Escape hatch: a host that is not declared `:loop_host` converges exactly
as before; a person can still run any role's tags alone with `mix
host.converge -- --tags TAG`.
