## ADDED Requirements

### Requirement: `deployment/FR-247` - a loop host converges from one declaration with one command

A repository whose `ops/host.exs` sets `kind: :loop_host` SHALL declare
no `release`, and its inventory SHALL list the machine under the
`loop` group with `lagrange_loop_group`, `lagrange_loop_accounts` (rows
of `name`, `repos`, and optionally the host profile's budget
keys) and `lagrange_loop_repos` (rows of `name`,
`branch` and optionally `path`). `mix host.converge` SHALL run the
`loop` play, whose roles are the `loop:` list of the kernel's
`roles.exs`: `base`, `toolchain`, `access`, `databases`, the kernel
facilities of `confinement`, and `loop_host`. A row naming an account
that does not exist on the host SHALL refuse the converge before any
task changes the host, naming the account and `mix host.person add`; the
play SHALL create no account. The play SHALL leave
`kernel.apparmor_restrict_unprivileged_userns` at 1 and SHALL grant user
namespaces to `/usr/bin/bwrap` through `confinement`'s AppArmor profile
tasks alone, which `loop_host` includes and which write the profile file
`/etc/apparmor.d/<loop product>-bwrap`; it SHALL write no profile of its
own, SHALL read back that each loop account runs `bwrap --unshare-user
--ro-bind / / /bin/true`, and SHALL remove any other profile file under
`/etc/apparmor.d` that attaches `/usr/bin/bwrap` and that no package
owns, so that exactly one profile grants `userns` to it. A second converge with
nothing changed on the host or in the declaration SHALL report no
changed task. A row key that names a credential (`password`, `token`,
`secret`, `key`, or a name the loop's `forbidden_env` patterns match)
SHALL refuse the converge before any task runs, naming the row and the
key and never its value. The `loop` play SHALL mask no service and SHALL
not touch the firewall.

#### Scenario: a clean Ubuntu 24.04 host converges, then converges to no change {#deployment/FR-247/S1}
- **GIVEN** a clean Ubuntu 24.04 host with accounts `dev1` and `dev2`, whose only hand-made leftover is `/etc/apparmor.d/bwrap` defining profile `bwrap` with `userns`, and a declaration naming both accounts, group `loopers` and one repository
- **WHEN** `mix host.converge` runs, then runs again
- **THEN** the first run exits 0 and the second reports `changed=0` for every task, `/etc/apparmor.d/bwrap` is gone, exactly one file under `/etc/apparmor.d` attaches `/usr/bin/bwrap`, `kernel.apparmor_restrict_unprivileged_userns` reads 1, and each of `dev1` and `dev2` runs `bwrap --unshare-user --ro-bind / / /bin/true` with exit 0

#### Scenario: a credential in a row is refused before anything runs {#deployment/FR-247/S2}
- **GIVEN** a loop declaration whose account row `dev1` carries `token: "abc"`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it raises naming `dev1` and `token`, the output holds no `abc`, and no `ansible-playbook` command runs

#### Scenario: a loop host declares no release {#deployment/FR-247/S3}
- **GIVEN** an `ops/host.exs` with `kind: :loop_host` and `release: "demo"`
- **WHEN** `LagrangeHost.load/1` reads it
- **THEN** it raises naming the file and saying a loop host has no `release`

### Requirement: `deployment/FR-248` - a loop host's tools are the repository's pins

The `loop` play SHALL read every tool of the `[tools]` table of
`mise.toml` at the declaring repository's root, install each at its
pinned version through the `toolchain` role, and link each installed
executable, found in the directories `mise bin-paths` reports for that
tool and version, into `/usr/local/bin`, replacing a link that points at
another version. The tools of this repository's file are `erlang`,
`elixir`, `node`, `uv`, `npm:@fission-ai/openspec`, `age` and `sops`, and
the play SHALL install and link all of them. A `[tools]` line that is not `name = "version"` with an
optional quoted name SHALL refuse the converge, naming the file, the
line number and the line. The play SHALL install `tmux`, `inotify-tools`
and `git` from apt. Its read-back SHALL run each linked executable's
version command as each loop account in a non-interactive SSH command
and fail naming the account, the executable, the version it reported
and the pin.

#### Scenario: every account sees the pinned versions with no shell setup {#deployment/FR-248/S1}
- **GIVEN** the converged host of `deployment/FR-247/S1` and a `mise.toml` pinning `uv`, `node`, `npm:@fission-ai/openspec`, `age` and `sops`
- **WHEN** `ssh dev2@host 'uv --version; node --version; openspec --version; age --version; sops --version; mix --version'` runs
- **THEN** each line reports the version `mise.toml` pins

#### Scenario: the pins come from mise.toml, not from the inventory {#deployment/FR-248/S2}
- **GIVEN** a loop declaration whose root `mise.toml` pins `uv = "0.10.9"` and `"npm:@fission-ai/openspec" = "1.11.0"`
- **WHEN** `LagrangeHost.Playbook.derive` writes the variables file
- **THEN** `lagrange_toolchain_pins` resolves to a map holding `uv: 0.10.9` and `npm:@fission-ai/openspec: 1.11.0`, and changing the file changes the map with no inventory edit

#### Scenario: a pin line the reader cannot read {#deployment/FR-248/S3}
- **GIVEN** a `mise.toml` whose `[tools]` holds `node = { version = "22" }` on line 4
- **WHEN** the loop play's pins are derived
- **THEN** the converge refuses naming `mise.toml`, line 4 and the line

### Requirement: `deployment/FR-249` - a loop host's database survives a PostgreSQL major change

The loop cluster SHALL be the cluster listening on
`lagrange_loop_db_port` (default 5432), whatever its name; with none,
the play SHALL create `<pinned major>/loop` there. When the loop cluster
runs a major older than `LAGRANGE_POSTGRES_VERSION`, the play SHALL
upgrade it with `pg_upgradecluster` in a mode that leaves the old
cluster intact, and the old cluster SHALL stay on disk on another port,
stopped, with `start.conf` set to `manual`; the converge SHALL print a
notice naming it and the command that drops it, and SHALL never drop
it. For each loop account the cluster SHALL hold a login role of the
account's name with `CREATEDB` and without `SUPERUSER` or `CREATEROLE`,
reachable by peer authentication over the local socket and holding no
password, and a database `lagrange_loop_<account>` it owns.

#### Scenario: a package that left no cluster, beside an older major {#deployment/FR-249/S1}
- **GIVEN** a host with cluster `17/main` on 5432 holding `lagrange_loop_dev1` with 1000 rows, and `postgresql-18` installed with no 18 cluster
- **WHEN** the loop play converges, then converges again
- **THEN** an 18 cluster listens on 5432 and `lagrange_loop_dev1` there holds the 1000 rows, `17/main` exists on another port, is down and has `start.conf` `manual`, the notice names `pg_dropcluster 17 main`, and the second run reports `changed=0`

#### Scenario: a fresh host gets the cluster and one role per account {#deployment/FR-249/S2}
- **GIVEN** a clean host and accounts `dev1` and `dev2`
- **WHEN** the loop play converges
- **THEN** `18/loop` listens on 5432, and `dev1` runs `psql -d lagrange_loop_dev1 -c 'create database t1'` over the socket with no password and succeeds

#### Scenario: an account cannot use another account's role {#deployment/FR-249/S3}
- **GIVEN** the converged host of S2
- **WHEN** `dev2` runs `psql -U dev1 -d lagrange_loop_dev1`
- **THEN** the connection is refused for peer authentication

#### Scenario: a cluster already on the pinned major is adopted by port {#deployment/FR-249/S4}
- **GIVEN** a host with `18/main` on 5432 holding roles `dev1` and `dev2`, and `17/main` on 5433 stopped and `manual`
- **WHEN** the loop play converges
- **THEN** no cluster is created, upgraded, started or stopped, `lagrange_loop_dev1` and `lagrange_loop_dev2` exist on `18/main`, and the notice names `17/main`

### Requirement: `deployment/FR-252` - each loop account runs its own rootless Docker for the test kit's containers, and the host names no test server

Test services come only from the test kit's containers
(`testing/FR-1107`), and the group `docker` is root-equivalent. The
`loop` play SHALL therefore give every loop account its own rootless
`dockerd`, and SHALL put no account in the group `docker`. For each
account it SHALL install the engine's rootless packages, keep a
subordinate uid range and a subordinate gid range of at least 65536 ids
in `/etc/subuid` and `/etc/subgid` that overlaps no other account's,
install and enable the account's `docker.service` as a `systemd --user`
unit with lingering on, and write `docker_host:
"unix:///run/user/<uid>/docker.sock"` into the account's host profile
(`deployment/FR-250`). It SHALL disable and stop the system
`docker.service` and `docker.socket`, and SHALL read back as each
account that `docker info` answers and reports `rootless` among its
security options. It SHALL export no `LAGRANGE_TEST_DATABASE_URL` and no
other variable that names a test database, object store or server, to SSH
sessions, to a `systemd --user` manager or in any file it writes, and
SHALL create no test database, test role or test cluster. The test kit's
containers `lagrange-test-pg` and `lagrange-test-garage` SHALL start and
answer under each account's rootless `dockerd` with the kit's own
arguments, unweakened. The account's database role keeps only the rights
of `deployment/FR-249`.

#### Scenario: an account has its own rootless dockerd {#deployment/FR-252/S1}
- **GIVEN** the converged host of `deployment/FR-247/S1`
- **WHEN** `ssh dev2@host 'id -nG; docker info --format "{{.SecurityOptions}}"'` runs, `dev2`'s host profile is read, and the loop play converges again
- **THEN** it exits 0 with no `sudo` or password prompt, the groups do not include `docker` even when the account was in it before the converge, the security options include `name=rootless`, the profile names `docker_host` as `unix:///run/user/<uid of dev2>/docker.sock`, `/etc/subuid` and `/etc/subgid` hold a range of at least 65536 for `dev1` and for `dev2` that do not overlap, and the second run reports `changed=0`

#### Scenario: the kit's containers run under rootless {#deployment/FR-252/S2}
- **GIVEN** the converged host of `deployment/FR-247/S1`
- **WHEN** `dev2` starts `lagrange-test-pg` through the test kit and `lagrange-test-garage` through `LagrangeTestKit.ObjectStore`, then reads each
- **THEN** `SHOW fsync` is `off` and `SHOW shared_buffers` is `256MB`, `/var/lib/postgresql` in the container is a tmpfs, each published port is bound to `127.0.0.1` on a port Docker picked, `pg_isready` answers on the published port, and the object store answers on its published port

#### Scenario: no root-equivalent path and no named test server {#deployment/FR-252/S3}
- **GIVEN** the converged host of `deployment/FR-247/S1`
- **WHEN** `getent group docker`, `systemctl is-enabled docker.socket docker.service`, `ssh dev1@host 'printenv LAGRANGE_TEST_DATABASE_URL'` and `sshd -T -C user=dev1,host=probe,addr=127.0.0.1` run
- **THEN** no loop account is a member of `docker` (the group may be absent or empty), neither unit is enabled or active, `printenv` prints nothing and exits 1, `sshd -T` holds no `setenv` line naming a database, and no file under `/etc/ssh/sshd_config.d` or `~/.config/environment.d` names `LAGRANGE_TEST_DATABASE_URL`

### Requirement: `deployment/FR-250` - each loop account works from one shared mirror

For each row of `lagrange_loop_repos` the play SHALL keep a bare mirror
`/srv/git/<name>.git` owned by group `lagrange_loop_group`, with the
setgid bit on its directories and `core.sharedRepository=group`, and
SHALL list each mirror path as a `safe.directory` in `/etc/gitconfig`.
It SHALL create a missing mirror, SHALL converge an existing mirror's
group, setgid bits and `core.sharedRepository` to the same values, and
SHALL never rewrite a mirror's refs. Each loop account SHALL be in the group and have lingering
enabled. For each repository an account's row names, the play SHALL
clone the mirror's `branch` into `path` (default `~/loops/<name>`) when
absent, and SHALL never reset, clean or check out an existing clone; an
existing clone whose `origin` is not the mirror SHALL keep its `origin`
and draw a warning naming both URLs. The play SHALL write the account's
host profile (`coding-loop/FR-140`) from its row, with `database`
naming the account's loop database and `docker_host` naming the
account's rootless socket (`deployment/FR-252`), and SHALL run `mix deps.get` and
`mix lagrange.loop setup` as the account only when the clone's
`mix.lock` or the profile changed since the last successful setup. A
file `~/.profile.loop` left by the hand setup SHALL draw a notice naming
it as superseded by the host profile; the play SHALL neither read nor
delete it.

#### Scenario: a second account fetches the first account's mirror {#deployment/FR-250/S1}
- **GIVEN** the converged host of `deployment/FR-247/S1`, its mirror created by the converge and pushed to by `dev1`
- **WHEN** `dev2` runs `git -C ~/loops/demo fetch origin`
- **THEN** it exits 0 and prints no `dubious ownership`

#### Scenario: an existing checkout keeps its work {#deployment/FR-250/S2}
- **GIVEN** `dev1`'s clone with one local commit and one uncommitted file
- **WHEN** the loop play converges
- **THEN** the commit and the file are unchanged and the clone's `HEAD` is where it was

#### Scenario: a mirror with no branch yet {#deployment/FR-250/S3}
- **GIVEN** a new repository row whose mirror the converge creates empty
- **WHEN** the loop play converges
- **THEN** the run exits 0, each account's clone of it is skipped with a warning naming the `git push` that fills the mirror, and every other task converges

#### Scenario: a hand-edited profile is restored {#deployment/FR-250/S4}
- **GIVEN** the converged host, `dev1`'s host profile edited by hand to name another database, and a `~/.profile.loop` in `dev1`'s home exporting `LAGRANGE_LOOP_DATABASE_URL`
- **WHEN** the loop play converges
- **THEN** the profile names `lagrange_loop_dev1` again, the task reports changed, `mix lagrange.loop setup` runs once for `dev1`, and the converge prints a notice naming `~/.profile.loop` as superseded and leaves the file as it was

### Requirement: `deployment/FR-251` - `mix host.probe --loop` names what a loop run would miss

`mix host.probe --loop [--host NAME] [--account NAME]` SHALL read, as
each loop account over SSH and changing nothing, each executable of
`deployment/FR-248` against its pin, `inotifywait` on the account's
`PATH` and `fs.inotify.max_user_watches` against the floor the
`confinement` role sets, `bwrap --unshare-user --ro-bind / / /bin/true`
exiting 0, the account's loop database answering, a fetch from each
mirror, each clone and its last setup, `docker info`, run with the
`docker_host` of the account's host profile, answering and reporting
`rootless` (`deployment/FR-252`), no `LAGRANGE_TEST_DATABASE_URL` in its
SSH environment (a `warn` when one is set, since no gate reads it), and
the agent CLI: present, and signed in as `claude auth status --json`
reports in `loggedIn`. It SHALL run no other
agent CLI command and read no file under the account's home but the
clone and the host profile. It SHALL print one `ok|warn|fail ITEM
DETAIL` row per account and item, each `fail` followed by `next:`, the
command that moves it forward (`mix host.converge --host NAME` for what
the converge provides, `claude auth login` as that account for a
signed-out CLI), and SHALL exit non-zero when any row fails.

#### Scenario: a tool missing for one account {#deployment/FR-251/S1}
- **GIVEN** a stubbed remote where `dev2`'s `uv --version` fails with `command not found` and every other check passes
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints `fail` naming `dev2`, `uv` and the pin `0.10.9`, then `next: mix host.converge --host NAME`, and exits non-zero

#### Scenario: a signed-out agent CLI {#deployment/FR-251/S2}
- **GIVEN** a stubbed remote where `dev1`'s `claude auth status --json` prints `{"loggedIn": false}`
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints `fail` naming `dev1` and the agent CLI, then `next:` naming `claude auth login` as `dev1`, and the only agent CLI command the remote received is `claude auth status --json`

#### Scenario: a ready host {#deployment/FR-251/S3}
- **GIVEN** a stubbed remote where every check passes for `dev1` and `dev2`
- **WHEN** `mix host.probe --loop --json` runs
- **THEN** it prints one `ok` object per account and item and exits 0

#### Scenario: a kernel facility an account lacks {#deployment/FR-251/S4}
- **GIVEN** a stubbed remote reporting `inotifywait` present and `fs.inotify.max_user_watches` 8192, against a floor of 524288, and `dev2`'s `bwrap --unshare-user --ro-bind / / /bin/true` failing with `Operation not permitted`
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints `fail` naming 8192 and 524288, then `fail` naming `dev2`, `bwrap` and `kernel.apparmor_restrict_unprivileged_userns`, each followed by `next: mix host.converge --host NAME`, and exits non-zero

#### Scenario: Docker an account cannot reach, one that is not rootless, and a test server named by the host {#deployment/FR-251/S5}
- **GIVEN** a stubbed remote where `dev2`'s `docker info` fails with `Cannot connect to the Docker daemon` at its rootless socket, and `dev1`'s `docker info` answers without `rootless` among its security options and its SSH environment holds `LAGRANGE_TEST_DATABASE_URL`
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints `fail` naming `dev2` and its user unit `docker.service`, `fail` naming `dev1` and `rootless`, each followed by `next: mix host.converge --host NAME`, prints `warn` naming `dev1` and the variable, and exits non-zero
