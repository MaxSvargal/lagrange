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
| Base packages, unattended updates, journal | `base` (`lagrange_base_packages`, `inotify-tools` on `lane/host-inotify`) | `tmux` on the loop play's list; masking turned off |
| mise and the pinned toolchain | `toolchain` (`tasks/host.yml`, `mise.yml`, `lagrange_toolchain_tools`, `lagrange_toolchain_pins`, the shared `MIX_HOME` hex and rebar) | pins read from `mise.toml`; links into `/usr/local/bin` |
| sshd hardening | `access` (`00-<product>-hardening.conf`) | nothing |
| PGDG source, pinned packages, held, cluster create, size, start, port read-back | `databases` (`packages.yml`, `cluster.yml`, `detect_version.yml`) | adoption by port, upgrade keeping the old cluster, account roles and loop databases |
| `fs.inotify.max_user_watches` and the other sysctls | `confinement` (`kernel_facilities.yml`, `lagrange_sysctls`) | nothing; the loop play imports those tasks alone |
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
kernel_facilities`, so its AppArmor and product slices stay out. The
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
installed by hand; `node = "22.23.4"` is already there. A Mac's `mise
install` then installs the same two, which is the point.

No TOML library: the file holds only `name = "version"` lines, and the
refusal keeps it that way.

### D3. Executables linked into `/usr/local/bin`

A non-interactive `ssh host 'cmd'` reads no profile script, and
Ubuntu's `~/.bashrc` returns before its body when not interactive, so a
`PATH` set in a shell file misses exactly the command an agent or a
gate runs. `/usr/local/bin` is on the default `PATH` of every account
and precedes `/usr/bin`. The toolchain role, on the loop play only,
links each executable of each pinned install's `bin` (and, for an
`npm:` tool, the package's `bin` entries) into `/usr/local/bin`; a link
that points elsewhere is replaced, a regular file of that name is
refused naming it, since it is someone's hand install. Elixir's scripts
find `erl` on `PATH`, so linking both is enough; the OTP `erl` script
carries its absolute root. The `toolchain` role already installs hex
and rebar into the pinned Elixir's `MIX_HOME`, which every account's
`mix` reads unless the account sets its own (RESHER's `~/.resher_env`
does; that stays the product's).

Rejected: mise shims. They need `MISE_DATA_DIR` and the config in each
account's environment, which is the shell-file problem again.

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
so the converge handles no credential. The profile's `database` is
`ecto://<account>@localhost/lagrange_loop_<account>?socket_dir=/var/run/postgresql`.
If Ecto's URL parser does not pass `socket_dir` through (task 3.3 checks
it first), `Lagrange.Loop.HostProfile` accepts a keyword list for
`database`, which is an SCR on `coding-loop/FR-140`.

### D5a. The test database URL reaches every way a suite is started

The suites need a role that may create, migrate and drop its own
databases, which `CREATEDB` and ownership give; trusted extensions
(`citext`, `pgcrypto`, `uuid-ossp`) need only the owner's `CREATE`, so no
suite needs `SUPERUSER`. The URL must reach a non-interactive `ssh host
'mix prepush'`, which reads no shell file (D3), and a lingering `systemd
--user` unit, which has no SSH session. The play writes
`/etc/ssh/sshd_config.d/50-lagrange-loop.conf` with one `Match User
<account>` block per account holding `SetEnv
LAGRANGE_TEST_DATABASE_URL=<url>` (OpenSSH 9.6 on Ubuntu 24.04; `SetEnv`
inside `Match` since 8.7), checked with `sshd -t` before the reload, and
`~/.config/environment.d/50-lagrange-loop.conf` for the user manager. The
URL holds the account's name literally, since `SetEnv` expands no token.
The probe reads the value an SSH session gets from `sshd -T -C
user=<account>,host=probe,addr=127.0.0.1`, then connects as the account
with it and reads `rolcreatedb`, so it checks what a prepush will see
without needing the account's key.

Rejected: `/etc/environment` and `pam_env.conf`. They are global, so a
per-account database needs `@{PAM_USER}` expansion that `sudo` and the
user manager do not apply alike, and every account on the machine would
carry the variable.

### D6. Mirrors and checkouts: create, never rewrite

`git init --bare --shared=group` makes the mirror, owned by root and the
loop group, with setgid directories so a push by any member keeps the
group. Ubuntu 24.04's git (2.43) matches `safe.directory` against whole
paths or `*`, not a path prefix, so `/etc/gitconfig` lists each mirror
path; `*` would trust every directory on the machine. The role reads the
mirror's refs and changes none: the mirror is filled by people's pushes
(`git push <host>:/srv/git/<name>.git develop`), and an empty one gives
the warning of `deployment/FR-250/S3`.

A clone is created with `lagrange-as <account> git clone --branch
<branch> <mirror> <path>`. An existing clone is only read: its `HEAD`,
its `origin` and its `mix.lock` hash. `loginctl enable-linger` keeps a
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
- The test database: `deployment/FR-252/S1` runs a suite's database
  setup as an account over SSH; `deployment/FR-251/S5` names a missing
  URL or right before a prepush spends its minutes.

## Migration of the acceptance host

`130.17.17.61` today: mise under `/opt/mise` with Node 24 and a hand
install of node 22.23.4, uv 0.10.9 and openspec 1.11.0; `18/main` on
5432 with roles `dev1` and `dev2` made by hand; `17/main` on 5433,
stopped and manual; `/srv/git/resher.git`; clones at `~/RESHER_2027_2`
and `~/loops/<name>`; `ufw`, fail2ban and xrdp. The host repo's rows
name the existing paths. A `--check` converge first shows what would
change: the `/usr/local/bin` links, the account databases if their
names differ, the profiles, the `safe.directory` lines and lingering.
Hand installs under `/usr/local/bin` that are regular files are refused
by name (D3), and the person removes them. `17/main` is adopted as the
kept old cluster and named in the notice.

## Risks / Trade-offs

- A Molecule run that clones and sets up a real checkout compiles the
  framework in the container, which is slow. The scenario seeds its
  mirror from a bundle of `HEAD` and reuses a mounted Hex cache; task 8
  records the wall as `MEASURED`, and over 30 minutes the setup half
  moves to a second scenario run by hand.
- `/usr/local/bin` links shadow apt packages of the same name (an apt
  `nodejs`). That is the intent on a loop host, and the probe names a
  version mismatch if a person's own `PATH` puts something else first.
- `pg_upgradecluster -m upgrade` needs space for a full copy. The task
  reads the cluster's size and the free space on its filesystem first
  and refuses, naming both, when the copy would not fit.
- The `sshd` drop-in's `Match User` blocks end at the end of their file,
  and the file sorts after `access`'s `00-` hardening, so a block cannot
  swallow a global setting; `sshd -t` runs before every reload, and a
  failing check leaves the running daemon's config as it was.
- The access role's `AllowAgentForwarding no` applies. A loop host
  reaches only its mirrors, so no account needs a forwarded agent.
