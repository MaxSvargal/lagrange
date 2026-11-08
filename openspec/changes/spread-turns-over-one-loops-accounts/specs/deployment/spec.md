## ADDED Requirements

### Requirement: `deployment/FR-264` - one Unix account owns every loop on a loop host, and the Claude accounts are directories it holds

`lagrange_loop_owner` SHALL be one mapping, the loop owner, with its
`name` and optionally the host profile's budget keys. The owner SHALL
run one loop per row of `lagrange_loop_repos`, from one checkout per
row, under one host profile, one loop database, one rootless engine and
one set of prepush seats. A declaration that sets `lagrange_loop_accounts`,
or whose owner carries `repos` or `watch`, SHALL refuse the converge
before any command runs: the former naming `lagrange_loop_owner`, which
holds the one owner, and `lagrange_loop_claude_accounts`, which holds
further sign-ins; the latter saying that the owner works in every
repository and that `watch` belongs on the repository row. A repository
row's `watch: true` SHALL enable and start that product's loop unit, and
its absence SHALL disable and stop it. Each row of
`lagrange_loop_claude_accounts` (`name`, optionally `dir` and `turns`)
SHALL name one agent CLI account. The row named after the owner with no
`dir` is the owner's own default sign-in: the play SHALL create no
directory for it, SHALL write it into the host profile with no `dir`, so
its turns run with `CLAUDE_CONFIG_DIR` unset (`coding-loop/FR-240`), and
SHALL leave `~/.claude` and `~/.claude.json` as they are. Every other row
SHALL have its own directory, `dir` or else
`~/.config/lagrange/claude/<name>` under the owner's home, which the
play SHALL create owned by the owner with mode 0700 when absent; no row
other than the owner's default MAY name `~/.claude`. The play SHALL
never read, write or move a file inside an account's directory except
through `claude plugin` as the owner, SHALL install there the plugins
each checkout's settings enable (`deployment/FR-255`), and SHALL write
the rows into the owner's host profile as `accounts` with each `dir`
expanded. The converge SHALL print, for each account that holds no
sign-in, the command that signs it in as the owner, `CLAUDE_CONFIG_DIR=<dir>
claude /login`, or `claude /login` for the default; it SHALL decide that
by the presence of the file name alone. A row with `user` and no `dir`
SHALL name that Unix user's own default sign-in, the `~/.claude` of that
user, and its `name` SHALL default to `user`; a row holding both `user`
and `dir` SHALL refuse the converge before any command runs, naming the
row. A row whose `user` is the owner is the owner's default sign-in. For
any other `user` the play SHALL create, read, copy and move nothing
under that user's home: it SHALL write the row into the host profile
with `user` and no `dir`, SHALL decide whether it holds a sign-in by the
file name alone, and SHALL print `claude /login` run as that user when
it holds none. The play SHALL add each such user to the loop group, and
SHALL write `/etc/sudoers.d/lagrange-loop-pool` letting the owner run,
through `sudo -n`, `lagrange-as` as those users and nothing else, and
SHALL remove that file when no row names such a user. With such a row
the directory that holds each of the owner's checkouts, where the loop
also keeps its worktrees and slots, SHALL be shared with the loop group:
every file the owner owns there in the group `lagrange_loop_group` and
group-writable, every such directory set-group-ID, each checkout's
`core.sharedRepository` set to `group`, and the owner's home and every
directory between it and the shared one traversable by the group through
an access control entry, with no other mode of the home changed.

#### Scenario: one owner, two Claude accounts {#deployment/FR-264/S1}
- **GIVEN** a declaration with the owner `dev1`, the repository rows `demo` (`watch: true`) and `fresh`, and the Claude account rows `dev1` (no `dir`) and `dev2`
- **WHEN** the loop play converges, and then converges again
- **THEN** `dev1` holds checkouts of `demo` and `fresh`, the unit of `demo` is enabled and that of `fresh` is not, `/home/dev1/.config/lagrange/claude/dev2` exists owned by `dev1` with mode 0700, no directory is made for `dev1`'s row, `dev1`'s host profile names `dev1` with no `dir` and `dev2` with an absolute one, the converge names the sign-in command for `dev2`, and the second run reports no change

#### Scenario: the old variable is refused {#deployment/FR-264/S2}
- **GIVEN** a declaration that sets `lagrange_loop_accounts` listing `dev1` and `dev2`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it raises naming `lagrange_loop_owner` and `lagrange_loop_claude_accounts`, and no `ansible-playbook` command runs

#### Scenario: another Unix user's default sign-in in the pool {#deployment/FR-264/S3}
- **GIVEN** the owner `dev1`, the repository row `demo` with its checkout made, and the Claude account rows `dev1` (no `dir`) and `{user: dev2}`, where `dev2`'s `~/.claude/.credentials.json` does not exist
- **WHEN** the loop play converges, and then converges again
- **THEN** `dev1`'s host profile names `dev2` with `user: "dev2"` and no `dir`, no directory is made for `dev2` and nothing under `dev2`'s home changes, the converge names `claude /login` as `dev2`, `/etc/sudoers.d/lagrange-loop-pool` lets `dev1` run `lagrange-as dev2` alone, the files of `demo`'s checkout and its directory belong to the loop group and are group-writable with set-group-ID directories and `core.sharedRepository` `group`, `dev1`'s home grants the group traverse, and the second run reports no change

#### Scenario: a Claude account row with both user and dir {#deployment/FR-264/S4}
- **GIVEN** a declaration whose Claude account row `dev2` holds `user: dev2` and `dir: /srv/claude/dev2`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it raises naming the row `dev2`, `user` and `dir`, and no `ansible-playbook` command runs

### Requirement: `deployment/FR-265` - the converge retires the loops of former loop accounts and keeps their data

Every account listed in `lagrange_loop_retired`, and no other, SHALL be
retired; a list naming the owner SHALL refuse the converge before any
task changes the host. The play SHALL retire them before it writes the
owner's checkouts, profile or green units, so that a former account's
loop or proof never runs beside the owner's. For each such account the
play SHALL read, as that account, whether the `systemd --user` units
`lagrange-green.path`, `lagrange-green.service`, `docker.service` and
each `lagrange-loop-*.service` in its unit directory are enabled or
active. When any is, it SHALL first disable those units and stop
`lagrange-green.path` when it is one of them, so nothing new starts;
then pause every start of each active loop unit's watch with `mix
lagrange.loop pause`, run as the account in that unit's checkout and
environment; then wait, at most `lagrange_loop_retire_wait` seconds (one
hour unless set), until `lagrange-green.service` and every
`lagrange-prepush-*` unit are inactive, each paused checkout's loop
database holds no live loop, and no process in a loop unit runs the
agent CLI, found by `claude` in its command line whatever program runs
it. Only then SHALL it stop the units it found enabled or active, and no
other, reporting a change only then. When a pause fails, the wait ends
with work still running, or the account's user manager does not answer,
the converge SHALL fail naming the account and what still runs, having
stopped nothing that runs. An account that a Claude account row names as
its `user` stays a pool account: the play SHALL neither disable nor stop
its `docker.service`, the engine its turns use, and SHALL stop its loop
and green units alone. It SHALL leave the account's group
membership, home, clones, prepush seats, loop database and agent CLI
sign-in as they are, and SHALL print a notice naming the account's
`~/loops` and `~/prepush` as no longer used by the loop, its checkouts
as paused, and `mix lagrange.loop release --force CHANGE` for a claim
its watch still holds, which otherwise lapses after an hour
(`coding-loop/FR-241`). A listed
account the host does not have SHALL draw a notice naming it and
nothing else.

#### Scenario: a former loop account is retired without loss {#deployment/FR-265/S1}
- **GIVEN** a host where `dev2`, listed in `lagrange_loop_retired`, runs `lagrange-loop-demo.service`, `lagrange-green.path` and its rootless `docker.service`, holds `~/loops/demo` with an unpushed commit, and the declaration's owner is `dev1`, and `dev3`, a member of the loop group not listed
- **WHEN** the loop play converges, and then converges again
- **THEN** none of `dev2`'s three units is enabled or active, `~/loops/demo` holds the commit, `dev2` is still in the loop group, `dev3`'s units are untouched, the converge names `~/loops` and `~/prepush` of `dev2`, and the second run reports no change

#### Scenario: a running proof is waited for, and a wait that ends fails the converge {#deployment/FR-265/S2}
- **GIVEN** `dev2`, listed in `lagrange_loop_retired`, whose `lagrange-green.service` is running a proof
- **WHEN** the loop play converges and the proof ends within `lagrange_loop_retire_wait`, and separately when it does not
- **THEN** in the first run `lagrange-green.path` is disabled and stopped before the proof ends, `docker.service` stops only after it, and the owner's checkouts are written after both; in the second the converge fails naming `dev2` and `lagrange-green.service`, `docker.service` is still active, and no owner checkout task ran

#### Scenario: the owner listed as retired {#deployment/FR-265/S3}
- **GIVEN** a declaration whose `lagrange_loop_retired` names the owner `dev1`
- **WHEN** the loop play converges
- **THEN** it fails naming `dev1` and `lagrange_loop_retired` before any task changes the host

#### Scenario: a retired account's running loop is waited for, and an account with no engine {#deployment/FR-265/S4}
- **GIVEN** `dev2`, listed in `lagrange_loop_retired`, whose `lagrange-loop-demo.service` is active with a live loop in its database, then with an agent CLI turn run by `node`, and who has no `docker.service`
- **WHEN** the loop play converges
- **THEN** `mix lagrange.loop pause` runs in the unit's checkout before any unit stops, the loop unit stops only after the database holds no live loop and the turn has ended, no stop names `docker.service`, and the converge succeeds

#### Scenario: a retired account that stays a pool account {#deployment/FR-265/S5}
- **GIVEN** `dev2`, listed in `lagrange_loop_retired` and named as `user` by a Claude account row, running `lagrange-loop-demo.service`, `lagrange-green.path` and `docker.service`
- **WHEN** the loop play converges, and then converges again
- **THEN** `lagrange-loop-demo.service` and `lagrange-green.path` are disabled and stopped, `docker.service` is neither disabled nor stopped, nothing under `dev2`'s `~/.claude` changes, `dev2` stays in the loop group, and the second run reports no change

## MODIFIED Requirements

### Requirement: `deployment/FR-247` - a loop host converges from one declaration with one command

A repository whose `ops/host.exs` sets `kind: :loop_host` SHALL declare
no `release`, and its inventory SHALL list the machine under the
`loop` group with `lagrange_loop_group`, `lagrange_loop_owner` (the
loop owner of `deployment/FR-264`, with its `name` and optionally the
host profile's budget keys), `lagrange_loop_repos` (rows of `name`,
`branch` and optionally `path`, `prepush` and `watch`) and optionally
`lagrange_loop_claude_accounts` and `lagrange_loop_retired`. `mix host.converge` SHALL run the
`loop` play, whose roles are the `loop:` list of the kernel's
`roles.exs`: `base`, `toolchain`, `access`, `databases`, the kernel
facilities of `confinement`, and `loop_host`. An owner, or a Claude account
row's `user`, naming an account that does not exist on the host SHALL
refuse the converge before any task changes the host, naming every such
account and `mix host.person add` for each; the play SHALL create no
account. The play SHALL leave
`kernel.apparmor_restrict_unprivileged_userns` at 1 and SHALL grant user
namespaces to `/usr/bin/bwrap` through `confinement`'s AppArmor profile
tasks alone, which `loop_host` includes and which write the profile file
`/etc/apparmor.d/<loop product>-bwrap`; it SHALL write no profile of its
own, SHALL read back that the loop owner runs `bwrap --unshare-user
--ro-bind / / /bin/true`, and SHALL remove any other profile file under
`/etc/apparmor.d` that attaches `/usr/bin/bwrap` and that no package
owns, so that exactly one profile grants `userns` to it. A second converge with
nothing changed on the host or in the declaration SHALL report no
changed task. An owner or row key that names a credential (`password`, `token`,
`secret`, `key`, or a name the loop's `forbidden_env` patterns match)
SHALL refuse the converge before any task runs, naming the row and the
key and never its value. The `loop` play SHALL mask no service and SHALL
not touch the firewall.

#### Scenario: a clean Ubuntu 24.04 host converges, then converges to no change {#deployment/FR-247/S1}
- **GIVEN** a clean Ubuntu 24.04 host with accounts `dev1` and `dev2`, whose only hand-made leftover is `/etc/apparmor.d/bwrap` defining profile `bwrap` with `userns`, and a declaration naming `dev1` as the loop owner, group `loopers` and one repository
- **WHEN** `mix host.converge` runs, then runs again
- **THEN** the first run exits 0 and the second reports `changed=0` for every task, `/etc/apparmor.d/bwrap` is gone, exactly one file under `/etc/apparmor.d` attaches `/usr/bin/bwrap`, `kernel.apparmor_restrict_unprivileged_userns` reads 1, and `dev1` runs `bwrap --unshare-user --ro-bind / / /bin/true` with exit 0

#### Scenario: a credential in a row is refused before anything runs {#deployment/FR-247/S2}
- **GIVEN** a loop declaration whose owner `dev1` carries `token: "abc"`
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
host profile (`coding-loop/FR-140`) from the owner and the Claude account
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

For the repository marked `prepush: true`, the `post-receive` hook of `deployment/FR-258` SHALL, for each push of `refs/heads/main` that is not a deletion, write the pushed sha to `lagrange-green-request` in the mirror through a temporary file moved into place, group-writable, and SHALL start no process and call no other account. When the write fails it SHALL write `<sha><TAB>request not written: <reason>` to `lagrange-green-failed` and still exit 0. The loop_host play SHALL install for the loop owner, and for no other account, a `systemd --user` `lagrange-green.path` unit with `PathChanged` on the request, enabled, and a oneshot `lagrange-green.service` that runs `lagrange-green <mirror> <sha> <lagrange-prepush>` with the sha read from the request; that one service SHALL be the only prover of the mirror, so `lagrange-green` SHALL take no lock, and SHALL move `green` only by a compare-and-swap against the value it read; when the swap loses, it SHALL read `green` again and go on as after a pass, writing the marker only when `green` did not move. A second converge SHALL change nothing. This replaces how `deployment/FR-258` starts `lagrange-green`; the proof itself is unchanged. When `lagrange-prepush` refuses the start because every seat is busy, `lagrange-green` SHALL wait for a running prepush the refusal names and start again from the mirror's current `main` tip; any other refusal SHALL write the marker. A running proof SHALL never be cancelled by `lagrange-green`; it runs to its end and a pass moves `green` to the sha it proved. When a proof ends, `lagrange-green` SHALL read the mirror's `main` and, when that tip is not the sha just proved and has no verdict, prove it next and skip every sha between, without waiting for another request; this holds after a failed proof too, which writes its marker first. `lagrange-green` SHALL exit without proving when `green` equals or descends from the sha, or `lagrange-green-failed` names the same sha, so the service never proves a failed main again and again; a different sha SHALL still be proved, and a person retries a failed sha by removing the marker.

#### Scenario: the converge installs and enables the units {#deployment/FR-262/S3}
- **GIVEN** a repository row marked `prepush: true`
- **WHEN** the loop play converges, and then converges again
- **THEN** the loop owner's `lagrange-green.path` watches the mirror's request, `lagrange-green.service` is a oneshot naming the helper, the mirror and the prepush helper, the path unit is linked into `paths.target.wants`, no other account has either unit, and the second converge reports no change

#### Scenario: a sha with a verdict is not proved again {#deployment/FR-262/S7}
- **GIVEN** `green` already equal to or past a main sha, or a failed marker naming a sha, and separately a passing proof whose compare-and-swap loses to a `green` moved to the proved sha meanwhile
- **WHEN** `lagrange-green` runs for the covered sha, for the failed sha requested again, and for the passing proof
- **THEN** neither of the first two starts a proof, both leave `green` and the marker as they are, and no lock file is created in the mirror; a newer sha is proved; the lost swap writes no marker and the run exits 0

### Requirement: `deployment/FR-251` - `mix host.probe --loop` names what a loop run would miss

`mix host.probe --loop [--host NAME]` SHALL read, as the loop owner over
SSH and changing nothing, each executable of `deployment/FR-248`
against its pin, `inotifywait` on the owner's `PATH` and
`fs.inotify.max_user_watches` against the floor the `confinement` role
sets, `bwrap --unshare-user --ro-bind / / /bin/true` exiting 0, the
owner's loop database answering, a fetch from each mirror, each clone
and its last setup, `docker info`, run with the `docker_host` of the
owner's host profile, answering and reporting `rootless`
(`deployment/FR-252`), no `LAGRANGE_TEST_DATABASE_URL` in its SSH
environment (a `warn` when one is set, since no gate reads it), and the
agent CLI: present, and, once for each account of
`lagrange_loop_claude_accounts` (once for the owner's default sign-in
when there is none), signed in as `claude auth status --json` reports in
`loggedIn`, run with `CLAUDE_CONFIG_DIR` set to that account's directory
and unset for the owner's default sign-in, and run as that user, with
`CLAUDE_CONFIG_DIR` unset, through its own `sudo -n lagrange-as USER`
for a row naming a `user` other than the owner. It SHALL run no other agent
CLI command and read no file under the owner's home but the clones and
the host profile. It SHALL print one `ok|warn|fail ITEM DETAIL` row per
item, the agent CLI row naming the account, each `fail` followed by
`next:`, the command that moves it forward (`mix host.converge --host
NAME` for what the converge provides, the sign-in command of
`deployment/FR-264` as the owner for a signed-out account), and SHALL
exit non-zero when any row fails.

#### Scenario: a tool missing for the owner {#deployment/FR-251/S1}
- **GIVEN** a stubbed remote where `dev1`'s `uv --version` fails with `command not found` and every other check passes
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints `fail` naming `dev1`, `uv` and the pin `0.10.9`, then `next: mix host.converge --host NAME`, and exits non-zero

#### Scenario: a signed-out Claude account {#deployment/FR-251/S2}
- **GIVEN** a stubbed remote and the Claude account rows `dev1` (no `dir`) and `dev2`, where `claude auth status --json` prints `{"loggedIn": false}` when `CLAUDE_CONFIG_DIR` names `dev2`'s directory and `{"loggedIn": true}` when it is unset
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints `ok` for the agent CLI of `dev1` and `fail` for that of `dev2`, then `next:` naming `CLAUDE_CONFIG_DIR=<dev2's directory> claude /login` as `dev1`, and the remote received `claude auth status --json` once with `CLAUDE_CONFIG_DIR` unset and once with it naming `dev2`'s directory, and no other agent CLI command

#### Scenario: a ready host {#deployment/FR-251/S3}
- **GIVEN** a stubbed remote where every check passes for `dev1`
- **WHEN** `mix host.probe --loop --json` runs
- **THEN** it prints one `ok` object per item and exits 0

#### Scenario: a kernel facility the owner lacks {#deployment/FR-251/S4}
- **GIVEN** a stubbed remote reporting `inotifywait` present and `fs.inotify.max_user_watches` 8192, against a floor of 524288, and `dev1`'s `bwrap --unshare-user --ro-bind / / /bin/true` failing with `Operation not permitted`
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints `fail` naming 8192 and 524288, then `fail` naming `dev1`, `bwrap` and `kernel.apparmor_restrict_unprivileged_userns`, each followed by `next: mix host.converge --host NAME`, and exits non-zero

#### Scenario: Docker the owner cannot reach or that is not rootless, and a test server named by the host {#deployment/FR-251/S5}
- **GIVEN** a stubbed remote where `dev1`'s `docker info` fails with `Cannot connect to the Docker daemon` at its rootless socket and its SSH environment holds `LAGRANGE_TEST_DATABASE_URL`, and separately one where `docker info` answers without `rootless` among its security options
- **WHEN** `mix host.probe --loop` runs on each
- **THEN** the first prints `fail` naming `dev1` and its user unit `docker.service`, followed by `next: mix host.converge --host NAME`, prints `warn` naming `dev1` and the variable, and exits non-zero; the second prints `fail` naming `dev1` and `rootless`

#### Scenario: a pool account that is another user's sign-in {#deployment/FR-251/S6}
- **GIVEN** a stubbed remote and the Claude account rows `dev1` (no `dir`) and `{user: dev2}`, where `claude auth status --json` prints `{"loggedIn": false}` when run as `dev2`
- **WHEN** `mix host.probe --loop` runs
- **THEN** the remote received the owner's probe through `lagrange-as dev1` with no agent CLI row for `dev2`, and a second probe through `lagrange-as dev2` asking only the agent CLI with `CLAUDE_CONFIG_DIR` unset, and it prints `fail` for the agent CLI of `dev2` with `next:` naming `claude /login` as `dev2`
