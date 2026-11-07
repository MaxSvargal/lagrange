## Context

`lagrange_host` converges a product's production host, and since
`host-owns-the-machine` a host repo (`kind: :host`), with roles listed in
`priv/ansible/roles/roles.exs` and composed into plays by
`LagrangeHost.Playbook`. Every role reads the host once, writes only
what differs and reads back what it wrote, so a second converge reports
no change.

A loop host is a different machine: it serves nothing, holds no
release, and runs people's and agents' coding loops on one or more
accounts that share repositories. The acceptance host `130.17.17.61` is
set up by hand today (RESHER's `docs/agents/dev-server.md`) and by
three scratchpad scripts: `bootstrap.sh` checks prerequisites, clones
`~/loops/<name>` and runs `mix lagrange.loop setup`; `loop-start.sh`
runs `mix lagrange.loop run --dry-run`, then starts the run in a
detached `tmux` session; `pg18-switch.sh` installs PostgreSQL 18, stops
17 and recreates the account roles. The proposal lists what each got
wrong.

What already exists and is reused, role by role:

| Need | Existing piece | What this change adds |
|---|---|---|
| Base packages, unattended updates, journal | `base` (`lagrange_base_packages`, `inotify-tools` on `lane/host-inotify`) | `tmux` and `dbus-user-session` on the loop play's list; masking turned off |
| mise and the pinned toolchain | `toolchain` (`tasks/host.yml`, `mise.yml`, `lagrange_toolchain_tools`, `lagrange_toolchain_pins`, the shared `MIX_HOME` hex and rebar) | pins read from `mise.toml`; links into `/usr/local/bin` |
| sshd hardening | `access` (`00-<product>-hardening.conf`) | nothing |
| PGDG source, pinned packages, held, cluster create, size, start, port read-back | `databases` (`packages.yml`, `cluster.yml`, `detect_version.yml`) | adoption by port, upgrade keeping the old cluster, account roles and loop databases |
| `fs.inotify.max_user_watches` and the other sysctls | `confinement` (`kernel_facilities.yml`, `lagrange_sysctls`) | nothing; the loop play imports those tasks alone |
| bwrap may create a user namespace under `apparmor_restrict_unprivileged_userns=1` | `confinement` (`apparmor_profiles.yml` writes and loads `<product>-bwrap` and `<product>-unshare`; `apparmor_bwrap.yml` reads back) | `loop_host` includes both; the read-back runs per loop account; a foreign profile on `/usr/bin/bwrap` is removed (D3a) |
| Running a command as an account under the pinned toolchain | `toolchain`'s `lagrange-as` (`as.yml`) | used by `loop_host` for clone, `deps.get` and `setup` |
| Reports and `next:` lines | `LagrangeHost.Report`, `LagrangeHost.Remote` | `--loop` rows |
| The host profile, the loop database URL, the service unit | `Lagrange.Loop.HostProfile` (`coding-loop/FR-140`), `mix lagrange.loop setup` (`FR-141`) | the converge writes the profile from the row |
| Tools a loop needs | `Lagrange.Loop.Preflight` (`loop: [tools:]`, `openspec` lookup) | nothing; the gate gains the same check |
| Environment, not code, failures | `testing/FR-1059` (`keep-lanes-from-filling-the-disk`), `testing/FR-1076` | kind `tool` |
| Detaching a run | `coding-loop/FR-008` (`drive-a-loop-from-a-chat-within-limits`) | the dry run first and one line at a time |

Candidates looked at and not taken: `priv/bin/bootstrap.sh` (a
product's first deploy, root-only, needs a release); `pg-upgrade.sh`
(`deployment/FR-031`, stops release slots, drops the old cluster after
`--link`); `add-a-person-to-the-host`'s `persons` role (owns accounts
and keys, not their toolchain; not landed); the `drift` role (needs the
host tree on the host, which a loop host does not keep).

What the three scratchpad scripts did by hand, and where each act lives
now (none stays a script):

| Act of the scripts | Home in this change |
|---|---|
| `bootstrap.sh`: created the loop accounts | Not created here. `deployment/FR-238` (`mix host.person add`) owns accounts; the play refuses a row whose account is missing, naming it (`deployment/FR-247`, task 1.2) |
| `bootstrap.sh`: checked prerequisites, cloned `~/loops/<name>`, ran `mix lagrange.loop setup` | D6 and D7 (`deployment/FR-250`, tasks 4.1, 4.2); the checks are the probe (`deployment/FR-251`, task 5.1) |
| `bootstrap.sh` and the shared mirrors: `/srv/git/*.git` | D6, including an existing hand-made mirror (`deployment/FR-250`, task 4.1) |
| `~/.profile.loop` exporting `LAGRANGE_LOOP_DATABASE_URL` over a peer socket | The host profile file, whose `database` wins over the variable (D5, D6; `deployment/FR-250`, task 4.2); the old file draws a notice and is never read or deleted |
| `pg18-switch.sh`: installed PostgreSQL 18, stopped 17, recreated the roles and the PG18 databases | D4 and D5 (`deployment/FR-249`, tasks 3.1 to 3.4) |
| `loop-start.sh`: dry run, then a detached `tmux` session | D10 (`coding-loop/FR-219`, task 7.1) |

## Goals / Non-Goals

**Goals:** one declaration and one command that make a clean Ubuntu
24.04 machine, or the hand-made acceptance host, ready for loops, with
a second run a no-op; versions that cannot drift from a Mac's; every
missing tool named before a run spends minutes; a Molecule proof.

**Non-Goals:** as in the proposal.

## Decisions

### D1. A third kind, `:loop_host`, with its own play

`LagrangeHost.load/1` accepts `kind: :loop_host`, refuses a `release`
for it as it does for `:host`, and `Playbook.derive` emits one play,
`Converge the loop host`, on `hosts: loop`, whose roles are the
`loop:` list of each `roles.exs`, as `host:`, `tenant:` and `products:`
are today. The kernel's list is `base`, `toolchain`, `access`,
`databases`, `confinement` and `loop_host`, with the play setting
`lagrange_masked_services: []` (the acceptance host's desktop uses
`upower` and `udisks2`), `lagrange_toolchain_owner: root` and
`lagrange_mise_data: /opt/mise`, the directory the acceptance host
already uses. `confinement` is included with `tasks_from:
kernel_facilities`, so its product slices stay out; its AppArmor tasks
come in through `loop_host` (D3a). The
firewall role is not in the list because it renders from tenant rows,
which a loop host has none of.

A profile inside `:host` was the alternative: it would make every
`:host` code path ask whether it serves tenants. A kind keeps the
existing plays untouched, which is what the Escape hatch promises.

Rejected: `lagrange_product` naming. Package roles read
`lagrange_product` for paths like `/etc/<product>`; the loop play sets
it to `lagrange-loop` so every path a reused role writes is under one
neutral name.

### D2. Pins from `mise.toml`, read by Ansible itself

`Playbook.derive` writes, for the loop play, `lagrange_toolchain_pins`
as a lookup over the declaring repository's `mise.toml`, the same way
it writes `lagrange_pin` over `services.env` today: one regular
expression over the `[tools]` table, `^"?([A-Za-z0-9@/:._-]+)"?\s*=\s*"([^"]+)"$`,
and `lagrange_toolchain_tools` as its keys. `LagrangeHost.Playbook`
checks the same table in Elixir before the playbook runs and refuses a
line the expression does not read (`deployment/FR-248/S3`), so a
person sees the line, not a Jinja error. The repository is the one the
host is declared from; for the acceptance host that is the host repo,
whose `mise.toml` a person keeps equal to the framework's with `mix
lagrange.upgrade`. This repository's `mise.toml` gains `uv = "0.10.9"`
and `"npm:@fission-ai/openspec" = "1.11.0"`, the versions the person
installed by hand; `node = "22.23.4"`, `age = "1.3.2"` and `sops =
"3.13.3"` are already there, so the file then names all five tools the
hand setup installed (`uv`, `node` 22, `openspec`, `age`, `sops`). A
Mac's `mise install` then installs the same two new ones, which is the
point. The reader needs no change for them, since it takes every
`[tools]` line; the `toolchain` role does, in three places it assumed
`erlang`, `elixir` and `node`: `templates/mise.toml.j2` writes the key
unquoted, which TOML refuses for `npm:@fission-ai/openspec`; the
install check and the read-back path are `installs/<key>/<version>/bin`,
but mise slugs an `npm:` key (`npm-fission-ai-openspec`) and installs
`age` and `sops`, which are single binaries, under a layout of their
own. The role therefore asks mise where each install is
(`mise where TOOL@VER`, `mise bin-paths TOOL@VER`) instead of building
the path, quotes every key, and installs `node` before any `npm:` tool
(task 2.4).

No TOML library: the file holds only `name = "version"` lines, and the
refusal keeps it that way.

### D3. Executables linked into `/usr/local/bin`

A non-interactive `ssh host 'cmd'` reads no profile script, and
Ubuntu's `~/.bashrc` returns before its body when not interactive, so a
`PATH` set in a shell file misses exactly the command an agent or a
gate runs. `/usr/local/bin` is on the default `PATH` of every account
and precedes `/usr/bin`. The toolchain role, on the loop play only,
links each executable found in the directories `mise bin-paths` reports
for each pinned install (for an `npm:` tool, the package's `bin`
entries; for `age` and `sops`, the binaries) into `/usr/local/bin`; a link
that points elsewhere is replaced, a regular file of that name is
refused naming it, since it is someone's hand install. Elixir's scripts
find `erl` on `PATH`, so linking both is enough; the OTP `erl` script
carries its absolute root. The `toolchain` role already installs hex
and rebar into the pinned Elixir's `MIX_HOME`, which every account's
`mix` reads unless the account sets its own (RESHER's `~/.resher_env`
does; that stays the product's).

Rejected: mise shims. They need `MISE_DATA_DIR` and the config in each
account's environment, which is the shell-file problem again.

### D3a. User namespaces for bwrap come from the platform's profile alone

Ubuntu 24.04 sets `kernel.apparmor_restrict_unprivileged_userns=1`, so
`bwrap --unshare-user` fails for an ordinary account and about 37
`lagrange_model_access` confinement tests fail with it. On 2026-11-07
the orchestrator wrote `/etc/apparmor.d/bwrap` by hand (`profile bwrap
/usr/bin/bwrap flags=(unconfined) { userns, include if exists <local/bwrap> }`)
and loaded it. The platform already has exactly this profile: the
`confinement` role's `apparmor_profiles.yml` renders
`product-bwrap.j2` to `/etc/apparmor.d/<product>-bwrap`, loads it, and
`apparmor_bwrap.yml` reads back that the serving account can run bwrap
and that the sysctl is still 1 (the exemption is the profile, not the
sysctl). The loop play does not write a second profile.

`loop_host` includes `confinement` with `tasks_from:
apparmor_profiles` and then `tasks_from: apparmor_bwrap`. The loop play
sets `lagrange_product: lagrange-loop`, so the file is
`/etc/apparmor.d/lagrange-loop-bwrap` (the profile inside is still named
`bwrap`), beside `lagrange-loop-unshare`. Three changes in `confinement`
make the tasks reusable:

- `apparmor_bwrap.yml` reads back for `lagrange_bwrap_accounts`, default
  the serving account; the loop play passes the loop accounts. The
  `bwrap --unshare-user --ro-bind / / /bin/true` command is unchanged.
- A new `apparmor_foreign.yml`, imported by `apparmor_profiles.yml`
  after the `unshare` attachment check, reads the files under
  `/etc/apparmor.d` that attach `/usr/bin/bwrap`, with the same grep as
  the `unshare` check (both `profile NAME /usr/bin/bwrap` and the bare
  form). For each file other than the platform's, `dpkg -S` decides: a
  file no package owns is removed when `lagrange_aa_remove_foreign` is
  true, which only the loop play sets; otherwise, and for a file a
  package owns, the read-back fails naming the file and the package, as
  the `unshare` check does. The hand-made `/etc/apparmor.d/bwrap` is
  such a file.
- The loader skips a profile whose name is already loaded, and the hand
  profile is named `bwrap` too. After a foreign file is removed the
  platform file is therefore reloaded with `apparmor_parser -r -W`, so
  the kernel's `bwrap` profile comes from the file the converge owns and
  survives the next boot.

Two profiles attaching one binary leave neither attached, as the
`unshare` check says; that is why only one file may remain.

What the drift check must flag (a loop host keeps no host tree, so it has
no drift timer; the same facts surface in `mix host.converge --check`
and in the probe): a file other than `<product>-bwrap` that attaches
`/usr/bin/bwrap` or `/usr/bin/unshare` (the removal task shows as
changed in check mode, since the reads run with `check_mode: false`); the
platform file differing from its rendered template; profile `bwrap` not
loaded; the sysctl at 0, the CI workaround that exempts every binary; and
an account that cannot create a user namespace. The probe repeats the
last as `bwrap` (`deployment/FR-251/S4`).

Rejected: setting the sysctl to 0 (it exempts every binary, tenant code
included) and a second profile under a name of the loop's own (two
attachments, D3a's first line).

### D4. The loop cluster is found by port, upgraded with the old kept

`databases/tasks/detect_version.yml` today reads the `platform`
cluster on 5432. The loop play passes `lagrange_db_clusters` as one row,
`{name: <found or loop>, port: lagrange_loop_db_port, role: loop}`,
where the name is the one `pg_lsclusters` reports on that port, so the
acceptance host's `18/main` is adopted with no rename
(`deployment/FR-249/S4`). `packages.yml` already drops a package's own
`main` cluster only when it just installed the package; the loop play
keeps that, and it no longer matters because the cluster is created by
`cluster.yml` either way, which is the fix for "apt installed 18 with
no cluster".

An older major on the port runs a new `databases/tasks/loop_upgrade.yml`
before `cluster.yml`: `pg_upgradecluster -v <pin> -m upgrade <old>
<name>`, which copies the data, gives the new cluster the old port and
moves the old one to the next free port, stopped. The task then sets
the old cluster's `start.conf` to `manual` and prints the notice with
`pg_dropcluster <old> <name>`. It never drops. A loop database holds
the run history (`coding-loop/FR-008`), and the person decides when the
old copy is no longer worth its disk. This is the opposite of
`pg-upgrade.sh`'s `--link` and drop, which suits a product host with
dumps and pgBackRest, not a dev host with neither.

### D5. Account roles over peer authentication

Each account gets `CREATE ROLE <account> LOGIN CREATEDB NOSUPERUSER
NOCREATEROLE` with no password, and a database `lagrange_loop_<account>`
it owns, through `community.postgresql` as the `postgres` account over
the socket. Debian's default `pg_hba.conf` line `local all all peer`
lets an account in as its own role and refuses it as another
(`deployment/FR-249/S3`). No password is generated, stored or written,
so the converge handles no credential. The OS account itself is not
created here (`deployment/FR-238` owns it); a pre-task of the play
refuses a row whose account `getent passwd` does not find, before any
task changes the host, and names `mix host.person add NAME`. The profile's `database` is
`ecto://<account>@localhost/lagrange_loop_<account>?socket_dir=/var/run/postgresql`.
If Ecto's URL parser does not pass `socket_dir` through (task 3.3 checks
it first), `Lagrange.Loop.HostProfile` accepts a keyword list for
`database`, which is an SCR on `coding-loop/FR-140`.

### D5a. Test services come only from the test kit's containers

A suite's PostgreSQL is `lagrange-test-pg` and its object store is
`lagrange-test-garage` (`LagrangeTestKit.ObjectStore`), both started by
the test kit on ports Docker picks (`testing/FR-1107`,
`gates/FR-015`). A loop host therefore exports no
`LAGRANGE_TEST_DATABASE_URL` and nothing else that names a test
server: a host variable would be a second database path, which the
reference-environment change removes. This replaces the earlier D5a,
which wrote a `SetEnv` drop-in and an `environment.d` file (SCR-001).

What the host owes instead is a Docker engine each account can reach
without root. The group `docker` is root-equivalent, so the owner chose
(2026-11-07, SCR-001) a rootless `dockerd` per loop account and no
account in that group. `loop_host` therefore, per account:

- installs the rootless packages once: `docker-ce`, `docker-ce-cli`,
  `docker-ce-rootless-extras`, `containerd.io` from Docker's apt
  repository, pinned in `services.env` and held as the PostgreSQL
  packages are, with `uidmap` (already in `lagrange_base_packages`),
  `dbus-user-session` and `slirp4netns` from Ubuntu. Which package
  provides `dockerd-rootless-setuptool.sh` on 24.04 is read on the Lima
  VM in task 3.5 before the source is fixed;
- disables and stops the system `docker.service` and `docker.socket`,
  since the package starts a rootful daemon whose socket is
  `root:docker`;
- keeps a subordinate uid range and gid range of at least 65536 ids
  for the account in `/etc/subuid` and `/etc/subgid`. An existing range
  is read and kept; a missing one is added with `usermod --add-subuids`
  and `--add-subgids` above the highest end in either file and not below
  `lagrange_subid_start`, so ranges never overlap;
- runs `dockerd-rootless-setuptool.sh install` as the account, under its
  user manager (`XDG_RUNTIME_DIR=/run/user/<uid>`; lingering is already
  on, D6), and enables `docker.service` as a user unit. The setup tool
  also writes a `rootless` Docker context, so a non-interactive `ssh
  host docker ...` reaches the account's socket with no variable;
- writes `docker_host: "unix:///run/user/<uid>/docker.sock"` into the
  host profile (D6), for what the loop starts and what the probe reads.
  `Lagrange.Loop.HostProfile` has a closed key list today, so task 4.4
  adds the key and has the loop pass it as `DOCKER_HOST`; if
  `coding-loop/FR-140` needs a changed block for that, task 4.4 writes
  the SCR and stops, as task 3.3 does for `database`.

Ubuntu 24.04's `apparmor_restrict_unprivileged_userns=1` restricts
`rootlesskit` as it restricts bwrap. Task 3.5 reads whether the
unconfined `rootlesskit` fails to create its namespace; if it does, it
gets a profile of the kind D3a describes, rendered by `confinement` from
a template beside `product-bwrap.j2`, attached to the package's
`/usr/bin/rootlesskit` with `userns` and `flags=(unconfined)`, one file
per binary. The sysctl stays 1.

The read-back runs `docker info --format '{{.SecurityOptions}}'` as the
account with the profile's `docker_host` and asserts `name=rootless`.
`mix host.probe --loop` runs the same over SSH and reports `fail` with
`rootless` or with the user unit when the socket refuses, and `warn` when
the account's SSH environment holds `LAGRANGE_TEST_DATABASE_URL`, which
no gate reads.

Rootless changes what the kit's containers see, so task 3.6 starts
`lagrange-test-pg` and `lagrange-test-garage` through the kit as an
account and checks what the kit relies on: the tuned flags
(`fsync=off` and the other `-c` settings the kit passes), the tmpfs on
`/var/lib/postgresql` and `--shm-size`, the `-p 127.0.0.1:<picked
port>:5432` binding that `published_port/1` reads back (rootlesskit's
port driver forwards loopback binds), and the sizing the kit derives from
`docker info`, whose memory is the host's, not a cgroup's, unless the
user manager has the memory controller delegated. A flag that rootless
refuses is not weakened here; it becomes a change to the kit under
`testing/FR-1107`'s owner.

The account's database role is as D5 gives it and no more; no test
database, role or cluster exists on the host.

Rejected: the group `docker` (root-equivalent; the owner's decision),
rootful Docker with a socket proxy (a second daemon to keep), and
exporting the URL and having the kit ignore it under
`GATEHOUSE_HERMETIC=1` (a variable every lane ignores and a bare `mix
test` obeys), and leaving the group to a person (`usermod` by hand on
every account). Left to `run-every-gate-in-one-reference-environment`:
whether a `GATEHOUSE_REFERENCE=1` marker is exported on a loop host.

### D6. Mirrors and checkouts: create, never rewrite

`git init --bare --shared=group` makes the mirror, owned by root and the
loop group, with setgid directories so a push by any member keeps the
group. Ubuntu 24.04's git (2.43) matches `safe.directory` against whole
paths or `*`, not a path prefix, so `/etc/gitconfig` lists each mirror
path; `*` would trust every directory on the machine. An existing
mirror, such as the acceptance host's hand-made `/srv/git/resher.git`,
has its group, setgid bits and `core.sharedRepository` converged to the
same values. The role reads the mirror's refs and changes none: the
mirror is filled by people's pushes
(`git push <host>:/srv/git/<name>.git develop`), and an empty one gives
the warning of `deployment/FR-250/S3`.

A clone is created with `lagrange-as <account> git clone --branch
<branch> <mirror> <path>`. An existing clone is only read: its `HEAD`,
its `origin` and its `mix.lock` hash. The host profile replaces the hand-made `~/.profile.loop`, which
exported `LAGRANGE_LOOP_DATABASE_URL` over a peer socket: `Lagrange.Loop.Repo`
reads the profile's `database` before the variable, so a leftover file
is inert but is a second source of truth, and the role prints a notice
naming it. It does not read the file and does not delete it; it is the
person's. `loginctl enable-linger` keeps a
detached run and a `systemd --user` unit (`coding-loop/FR-141`) alive
after the person logs out.

### D7. Setup runs on a stamp, so a rerun is a no-op

`mix deps.get` and `mix lagrange.loop setup` are slow and always report
a change to Ansible. The role keeps
`~/.local/state/lagrange/loop_setup.<repo>` holding the sha256 of the
clone's `mix.lock` and of the host profile at the last successful
setup, and runs both only when that differs. The stamp is written after
`setup` exits 0, so a failed setup reruns next time.

### D8. The probe reads as the account, through the same report

`mix host.probe --loop` sends one read-only script per account through
`LagrangeHost.Remote` with `sudo -u <account> -i`, which prints the
`ok|warn|fail` rows `LagrangeHost.Report` already parses. The agent CLI
check runs `claude auth status --json` and reads `loggedIn`, as
`batch-the-tasks-that-need-a-signed-in-cli` does in the loop; nothing
under `~/.claude` is read. The inotify check is the one the scripts
lacked: `command -v inotifywait` as the account and
`/proc/sys/fs/inotify/max_user_watches` against `confinement`'s
`lagrange_sysctls` value. The converge ends with the same script in
warning mode, so a person sees the rows after every converge, and a
missing sign-in never fails a converge.

### D9. The gate's tool check

`Gatehouse.Step` gains `tools: []` (its existing `needs:` names steps,
not executables). The runner, once it knows the due steps, calls
`System.find_executable/1` for each declared tool before the first step
and reports through `testing/FR-1059`'s `environment` outcome, kind
`tool`. The fix is `mise install` when the root's `mise.toml` pins a
tool providing the executable (`uvx` is provided by `uv`, which the
check knows by a small alias table in Gatehouse: `uvx` to `uv`, `npx`
to `node`), else the step's fix. After a step, an `:enoent` or `command
not found` line whose executable `find_executable` does not resolve is
confirmed as kind `tool`, which catches a step that forgot to declare.
In this repository `ansible_lint` and `packages compile alone` declare
`uvx`, and `openspec.check` declares `openspec`.

### D10. A detached start is a dry run, then a detach

`run --detach` calls the code path of `run --dry-run` and the
preflight in the caller's process; only when both pass does it detach
by `coding-loop/FR-008`'s mechanism. The loop's record of running
detached loops (`status`) answers "already running" for the first
change and the checkout. The log is `<loop root>/logs/<loop id>.log`,
the detached process's stdout and stderr, ended with `exit=<status>`,
which is what `loop-start.sh` gave the person through `tmux`. A person
who wants to watch runs `mix lagrange.loop log LOOP` or `tail -f` on
the printed path; `tmux` stays installed for people's own sessions.

## Enforcement

- Idempotence: the `loop_host` Molecule scenario's `idempotence` step
  fails on any changed task (`deployment/FR-247/S1`), and `mix
  host.scenarios affected` names the scenario for any change under the
  roles it reaches.
- Pins: `deployment/FR-248/S1` runs every linked executable as an
  account and compares with `mise.toml`; the probe repeats it on a real
  host.
- Credentials: `deployment/FR-247/S2` refuses a credential-named key in
  Elixir before Ansible runs; `deployment/FR-251/S2` asserts the probe's
  only agent CLI command.
- Tools before a gate: `testing/FR-1106/S1` and `S3`.
- Rootless Docker and no test URL: `deployment/FR-252/S1` runs `docker
  info` as an account over SSH and asserts `rootless`, `S2` finds no variable naming a test server, and
  `deployment/FR-251/S5` names a refused socket before a gate spends its
  minutes.
- Namespaces for bwrap: `deployment/FR-247/S1` runs bwrap as each
  account after the converge removed the hand-made profile, and
  `deployment/FR-251/S4` repeats it on a real host.

## Migration of the acceptance host

`130.17.17.61` today: mise under `/opt/mise` with Node 24 and a hand
install of node 22.23.4, uv 0.10.9 and openspec 1.11.0; `18/main` on
5432 with roles `dev1` and `dev2` made by hand; `17/main` on 5433,
stopped and manual; `/srv/git/resher.git`; clones at `~/RESHER_2027_2`
and `~/loops/<name>`; `ufw`, fail2ban and xrdp. The host repo's rows
name the existing paths. A `--check` converge first shows what would
change: the `/usr/local/bin` links, the account databases if their
names differ, the profiles, the removal of the hand-made
`/etc/apparmor.d/bwrap` (the platform's `lagrange-loop-bwrap` replaces
it), the stopped system `docker.service`, the rootless engine of each
account, the `safe.directory` lines and lingering. The
hand-made `~/.profile.loop` of each account draws a notice, not a
change.
Hand installs under `/usr/local/bin` that are regular files are refused
by name (D3), and the person removes them. `17/main` is adopted as the
kept old cluster and named in the notice.

## Risks / Trade-offs

- A Molecule run that clones and sets up a real checkout compiles the
  framework in the container, which is slow. The scenario seeds its
  mirror from a bundle of `HEAD` and reuses a mounted Hex cache; task 8
  records the wall as `MEASURED` (2026-11-07: `loop_host` 406 s, `loop_host_adopt` 158 s, so the setup half stays in the scenario), and over 30 minutes the setup half
  moves to a second scenario run by hand.
- `/usr/local/bin` links shadow apt packages of the same name (an apt
  `nodejs`). That is the intent on a loop host, and the probe names a
  version mismatch if a person's own `PATH` puts something else first.
- `pg_upgradecluster -m upgrade` needs space for a full copy. The task
  reads the cluster's size and the free space on its filesystem first
  and refuses, naming both, when the copy would not fit.
- Rootless Docker is not the engine the kit's author may have tried.
  Its port driver, its `slirp4netns` or `pasta` networking, its
  unprivileged `sysctl` and the missing cgroup memory limit can each
  refuse a flag the kit passes. Task 3.6 starts both containers as an
  account before anything depends on them, and a refused flag becomes
  a change to the kit, never a weaker flag here.
- A rootless engine needs a running user manager. Lingering (D6) keeps
  it across logout; the probe's `rootless` row names the user unit when
  the socket refuses, and a reboot with a failing `docker.service` user
  unit shows there first.
- Docker's apt repository is a new source of packages on the host. The
  pin and hold in `services.env` and the repository's key, fetched once
  and checked against a recorded fingerprint, are the same discipline as
  PostgreSQL's; the converge never installs an unpinned engine.
- A published container port bypasses `ufw`. The loop play leaves the
  firewall alone, and where the kit binds its ports is
  `testing/FR-1107`'s.
- Removing a foreign AppArmor profile is the one place the converge deletes
  a file it did not write. It does so only for a file no package owns
  that attaches `/usr/bin/bwrap`, only on the loop play, and the check run
  shows it first.
- The access role's `AllowAgentForwarding no` applies. A loop host
  reaches only its mirrors, so no account needs a forwarded agent.
