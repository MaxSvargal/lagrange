## ADDED Requirements

### Requirement: `deployment/FR-264` - one Unix account owns every loop on a loop host, and the Claude accounts are directories it holds

`lagrange_loop_accounts` SHALL hold exactly one row, the loop owner,
with its `name` and optionally the host profile's budget keys. The owner
SHALL run one loop per row of `lagrange_loop_repos`, from one checkout
per row, under one host profile, one loop database, one rootless engine
and one set of prepush seats. A declaration with more than one row, or
whose owner row carries `repos` or `watch`, SHALL refuse the converge
before any command runs, naming the row and saying that the owner works
in every repository, that `watch` belongs on the repository row, and
that further sign-ins belong in `lagrange_loop_claude_accounts`. A
repository row's `watch: true` SHALL enable and start that product's
loop unit, and its absence SHALL disable and stop it. Each row of
`lagrange_loop_claude_accounts` (`name`, optionally `dir` and `turns`)
SHALL name one agent CLI account: the play SHALL create its directory,
`dir` or else `~/.config/lagrange/claude/<name>` under the owner's home,
owned by the owner with mode 0700 when absent, SHALL never read, write
or move a file inside it except through `claude plugin` as the owner,
SHALL install there the plugins each checkout's settings enable
(`deployment/FR-255`), and SHALL write the rows into the owner's host
profile as `accounts` (`coding-loop/FR-240`) with each `dir` expanded.
The converge SHALL print, for each account directory that holds no
sign-in, the command that signs it in, `CLAUDE_CONFIG_DIR=<dir> claude
/login`, run as the owner; it SHALL decide that by the presence of the
file name alone.

#### Scenario: one owner, two Claude accounts {#deployment/FR-264/S1}
- **GIVEN** a declaration with the owner row `dev1`, the repository rows `demo` (`watch: true`) and `fresh`, and the Claude account rows `dev1` (`dir: ~/.claude`) and `dev2`
- **WHEN** the loop play converges, and then converges again
- **THEN** `dev1` holds checkouts of `demo` and `fresh`, the unit of `demo` is enabled and that of `fresh` is not, `/home/dev1/.config/lagrange/claude/dev2` exists owned by `dev1` with mode 0700, `dev1`'s host profile names both accounts with absolute directories, the converge names the sign-in command for `dev2`, and the second run reports no change

#### Scenario: a second loop account is refused {#deployment/FR-264/S2}
- **GIVEN** a declaration whose `lagrange_loop_accounts` lists `dev1` and `dev2`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it raises naming `dev2` and `lagrange_loop_claude_accounts`, and no `ansible-playbook` command runs

### Requirement: `deployment/FR-265` - the converge retires the loops of former loop accounts and keeps their data

For every member of `lagrange_loop_group` other than the loop owner, the
play SHALL read, as that member, whether the `systemd --user` units
`lagrange-green.path`, `lagrange-green.service`, `docker.service` and
each `lagrange-loop-*.service` in its unit directory are enabled or
active, and SHALL disable and stop those that are, reporting a change
only then. It SHALL leave the member's group membership, home, clones,
prepush seats, loop database and agent CLI sign-in as they are, and SHALL
print a notice naming the member's `~/loops` and `~/prepush` as no longer
used by the loop. A member whose user manager does not answer SHALL draw
a warning naming it, and the converge SHALL go on.

#### Scenario: a former loop account is retired without loss {#deployment/FR-265/S1}
- **GIVEN** a host where `dev2`, a member of the loop group, runs `lagrange-loop-demo.service`, `lagrange-green.path` and its rootless `docker.service`, holds `~/loops/demo` with an unpushed commit, and the declaration's owner is `dev1`
- **WHEN** the loop play converges, and then converges again
- **THEN** none of `dev2`'s three units is enabled or active, `~/loops/demo` holds the commit, `dev2` is still in the loop group, the converge names `~/loops` and `~/prepush` of `dev2`, and the second run reports no change

## MODIFIED Requirements

### Requirement: `deployment/FR-247` - a loop host converges from one declaration with one command

A repository whose `ops/host.exs` sets `kind: :loop_host` SHALL declare
no `release`, and its inventory SHALL list the machine under the
`loop` group with `lagrange_loop_group`, `lagrange_loop_accounts` (one
row, the loop owner of `deployment/FR-264`, with its `name` and
optionally the host profile's budget keys), `lagrange_loop_repos` (rows
of `name`, `branch` and optionally `path`, `prepush` and `watch`) and
optionally `lagrange_loop_claude_accounts`. `mix host.converge` SHALL run the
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
own, SHALL read back that the loop owner runs `bwrap --unshare-user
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
- **GIVEN** a clean Ubuntu 24.04 host with accounts `dev1` and `dev2`, whose only hand-made leftover is `/etc/apparmor.d/bwrap` defining profile `bwrap` with `userns`, and a declaration naming `dev1` as the loop owner, group `loopers` and one repository
- **WHEN** `mix host.converge` runs, then runs again
- **THEN** the first run exits 0 and the second reports `changed=0` for every task, `/etc/apparmor.d/bwrap` is gone, exactly one file under `/etc/apparmor.d` attaches `/usr/bin/bwrap`, `kernel.apparmor_restrict_unprivileged_userns` reads 1, and `dev1` runs `bwrap --unshare-user --ro-bind / / /bin/true` with exit 0

#### Scenario: a credential in a row is refused before anything runs {#deployment/FR-247/S2}
- **GIVEN** a loop declaration whose account row `dev1` carries `token: "abc"`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it raises naming `dev1` and `token`, the output holds no `abc`, and no `ansible-playbook` command runs

#### Scenario: a loop host declares no release {#deployment/FR-247/S3}
- **GIVEN** an `ops/host.exs` with `kind: :loop_host` and `release: "demo"`
- **WHEN** `LagrangeHost.load/1` reads it
- **THEN** it raises naming the file and saying a loop host has no `release`

### Requirement: `deployment/FR-250` - the loop owner works from one shared mirror

For each row of `lagrange_loop_repos` the play SHALL keep a bare mirror
`/srv/git/<name>.git` owned by group `lagrange_loop_group`, with the
setgid bit on its directories and `core.sharedRepository=group`, and
SHALL list each mirror path as a `safe.directory` in `/etc/gitconfig`.
It SHALL create a missing mirror, SHALL converge an existing mirror's
group, setgid bits and `core.sharedRepository` to the same values, and
SHALL never rewrite a mirror's refs. The loop owner SHALL be in the group and have lingering
enabled. For each repository row, the play SHALL
clone the mirror's `branch` into `path` (default `~/loops/<name>`) of the owner when
absent, and SHALL never reset, clean or check out an existing clone; an
existing clone whose `origin` is not the mirror SHALL keep its `origin`
and draw a warning naming both URLs. The play SHALL write the owner's
host profile (`coding-loop/FR-140`) from its row and the Claude account
rows, with `database` naming the owner's loop database and `docker_host`
naming the owner's rootless socket (`deployment/FR-252`), and SHALL run `mix deps.get` and
`mix lagrange.loop setup` as the owner only when the clone's
`mix.lock` or the profile changed since the last successful setup. A
file `~/.profile.loop` left by the hand setup SHALL draw a notice naming
it as superseded by the host profile; the play SHALL neither read nor
delete it.

#### Scenario: a group member's push is fetched by the owner {#deployment/FR-250/S1}
- **GIVEN** the converged host of `deployment/FR-247/S1`, its mirror created by the converge and pushed to by `dev2`, a member of the loop group
- **WHEN** `dev1` runs `git -C ~/loops/demo fetch origin`
- **THEN** it exits 0 and prints no `dubious ownership`

#### Scenario: an existing checkout keeps its work {#deployment/FR-250/S2}
- **GIVEN** `dev1`'s clone with one local commit and one uncommitted file
- **WHEN** the loop play converges
- **THEN** the commit and the file are unchanged and the clone's `HEAD` is where it was

#### Scenario: a mirror with no branch yet {#deployment/FR-250/S3}
- **GIVEN** a new repository row whose mirror the converge creates empty
- **WHEN** the loop play converges
- **THEN** the run exits 0, the owner's clone of it is skipped with a warning naming the `git push` that fills the mirror, and every other task converges

#### Scenario: a hand-edited profile is restored {#deployment/FR-250/S4}
- **GIVEN** the converged host, `dev1`'s host profile edited by hand to name another database, and a `~/.profile.loop` in `dev1`'s home exporting `LAGRANGE_LOOP_DATABASE_URL`
- **WHEN** the loop play converges
- **THEN** the profile names `lagrange_loop_dev1` again, the task reports changed, `mix lagrange.loop setup` runs once for `dev1`, and the converge prints a notice naming `~/.profile.loop` as superseded and leaves the file as it was

### Requirement: `deployment/FR-252` - the loop owner runs one rootless Docker for the test kit's containers, and the host names no test server

Test services come only from the test kit's containers
(`testing/FR-1107`), and the group `docker` is root-equivalent. The
`loop` play SHALL therefore give the loop owner one rootless
`dockerd`, shared by every product loop and prepush seat on the host,
and SHALL put no loop account in the group `docker`. For the owner it SHALL install the engine's rootless packages, keep a
subordinate uid range and a subordinate gid range of at least 65536 ids
in `/etc/subuid` and `/etc/subgid` that overlaps no other account's,
install and enable the owner's `docker.service` as a `systemd --user`
unit with lingering on, and write `docker_host:
"unix:///run/user/<uid>/docker.sock"` into the owner's host profile
(`deployment/FR-250`). It SHALL disable and stop the system
`docker.service` and `docker.socket`, and SHALL read back as the owner
that `docker info` answers and reports `rootless` among its
security options. It SHALL export no `LAGRANGE_TEST_DATABASE_URL` and no
other variable that names a test database, object store or server, to SSH
sessions, to a `systemd --user` manager or in any file it writes, and
SHALL create no test database, test role or test cluster. The test kit's
containers `lagrange-test-pg` and `lagrange-test-garage` SHALL start and
answer under the owner's rootless `dockerd` with the kit's own
arguments, unweakened. The owner's database role keeps only the rights
of `deployment/FR-249`.

#### Scenario: the owner has its own rootless dockerd {#deployment/FR-252/S1}
- **GIVEN** the converged host of `deployment/FR-247/S1`
- **WHEN** `ssh dev1@host 'id -nG; docker info --format "{{.SecurityOptions}}"'` runs, `dev1`'s host profile is read, and the loop play converges again
- **THEN** it exits 0 with no `sudo` or password prompt, the groups do not include `docker` even when the account was in it before the converge, the security options include `name=rootless`, the profile names `docker_host` as `unix:///run/user/<uid of dev1>/docker.sock`, `/etc/subuid` and `/etc/subgid` hold a range of at least 65536 for `dev1`, and the second run reports `changed=0`

#### Scenario: the kit's containers run under rootless {#deployment/FR-252/S2}
- **GIVEN** the converged host of `deployment/FR-247/S1`
- **WHEN** `dev1` starts `lagrange-test-pg` through the test kit and `lagrange-test-garage` through `LagrangeTestKit.ObjectStore`, then reads each
- **THEN** `SHOW fsync` is `off` and `SHOW shared_buffers` is `256MB`, `/var/lib/postgresql` in the container is a tmpfs, each published port is bound to `127.0.0.1` on a port Docker picked, `pg_isready` answers on the published port, and the object store answers on its published port

#### Scenario: no root-equivalent path and no named test server {#deployment/FR-252/S3}
- **GIVEN** the converged host of `deployment/FR-247/S1`
- **WHEN** `getent group docker`, `systemctl is-enabled docker.socket docker.service`, `ssh dev1@host 'printenv LAGRANGE_TEST_DATABASE_URL'` and `sshd -T -C user=dev1,host=probe,addr=127.0.0.1` run
- **THEN** no loop account is a member of `docker` (the group may be absent or empty), neither unit is enabled or active, `printenv` prints nothing and exits 1, `sshd -T` holds no `setenv` line naming a database, and no file under `/etc/ssh/sshd_config.d` or `~/.config/environment.d` names `LAGRANGE_TEST_DATABASE_URL`

### Requirement: `deployment/FR-262` - the mirror hook records a request and the loop owner proves it

For the repository marked `prepush: true`, the `post-receive` hook of `deployment/FR-258` SHALL, for each push of `refs/heads/main` that is not a deletion, write the pushed sha to `lagrange-green-request` in the mirror through a temporary file moved into place, group-writable, and SHALL start no process and call no other account. When the write fails it SHALL write `<sha><TAB>request not written: <reason>` to `lagrange-green-failed` and still exit 0. The loop_host play SHALL install for the loop owner, and for no other account, a `systemd --user` `lagrange-green.path` unit with `PathChanged` on the request, enabled, and a oneshot `lagrange-green.service` that runs `lagrange-green <mirror> <sha> <lagrange-prepush>` with the sha read from the request; that one service SHALL be the only prover of the mirror, so `lagrange-green` SHALL take no lock, and SHALL move `green` only by a compare-and-swap against the value it read. A second converge SHALL change nothing. This replaces how `deployment/FR-258` starts `lagrange-green`; the proof itself is unchanged. When `lagrange-prepush` refuses the start because every seat is busy, `lagrange-green` SHALL wait for a running prepush the refusal names and start again from the mirror's current `main` tip; any other refusal SHALL write the marker. While a proof runs, `lagrange-green` SHALL check the mirror's `main` at an interval (30 seconds unless `LAGRANGE_GREEN_SUPERSEDE_POLL` sets it) and, when `main` is a strict descendant of the sha being proven, SHALL cancel that proof with `lagrange-prepush --cancel`, write no marker, move no `green` and exit 0 so the service proves the new request. `lagrange-green` SHALL exit 0 without proving when `green` equals or descends from the sha; a sha the marker names as failed SHALL be proved again when it is requested again.

#### Scenario: a push by another user writes the request and starts nothing {#deployment/FR-262/S1}
- **GIVEN** the converged mirror and a pusher who is not the loop owner
- **WHEN** `main` is pushed, and separately another branch
- **THEN** `lagrange-green-request` holds the sha, is group-writable, and no proof process starts, no `green` moves and no marker is written; the other branch writes no request

#### Scenario: a request that cannot be written is recorded {#deployment/FR-262/S2}
- **GIVEN** the move of the request into place fails
- **WHEN** `main` is pushed
- **THEN** the push succeeds, no request or temporary file remains, and `lagrange-green-failed` holds the sha and the reason

#### Scenario: the converge installs and enables the units {#deployment/FR-262/S3}
- **GIVEN** a repository row marked `prepush: true`
- **WHEN** the loop play converges, and then converges again
- **THEN** the loop owner's `lagrange-green.path` watches the mirror's request, `lagrange-green.service` is a oneshot naming the helper, the mirror and the prepush helper, the path unit is linked into `paths.target.wants`, and the second converge reports no change

#### Scenario: a push during a running proof is proven after it {#deployment/FR-262/S4}
- **GIVEN** `lagrange-green.service` is running a proof
- **WHEN** a push of `main` rewrites the request to a new sha before the proof ends
- **THEN** the service proves the new sha before it exits, and exits when the request equals the sha it last proved

#### Scenario: a start refused for busy seats waits and starts again {#deployment/FR-262/S5}
- **GIVEN** every seat of the loop owner is busy with a running proof
- **WHEN** `lagrange-green` starts a proof and the start is refused for busy seats
- **THEN** it waits for the running proof, starts again, moves `green` to the tip and writes no marker; a refusal for any other reason writes the marker and waits for nothing

#### Scenario: a newer main cancels the running green proof {#deployment/FR-262/S6}
- **GIVEN** `lagrange-green` is waiting on a proof of a main sha
- **WHEN** the mirror's `main` becomes a strict descendant of that sha
- **THEN** the proof is cancelled, no marker is written and `lagrange-green` exits 0; a `main` unchanged until the end proves as before, and a `main` moved to a non-descendant does not cancel

#### Scenario: a sha green covers is not proved again {#deployment/FR-262/S7}
- **GIVEN** `green` already equal to or past a main sha, or a failed marker naming a sha
- **WHEN** `lagrange-green` runs for the covered sha, and for the failed sha requested again
- **THEN** the covered sha starts no proof and leaves `green` and the marker as they are, and the failed sha is proved again; a newer sha is proved
