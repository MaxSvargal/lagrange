# SCR-001: deployment/FR-252 exports a test database URL that testing/FR-1107 forbids

Status: proposed

Recommended: drop the export, give every loop account its own rootless Docker engine (no account in the group `docker`), and probe `docker info` for `rootless` instead of the URL.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-252`, `deployment/FR-251/S5`, and against them `testing/FR-1107` and `gates/FR-015`
Iterations affected: 0 (found by the owner on 2026-11-07, before any code)
Cost to date on this criterion: $0.00

## Current text

`deployment/FR-252` of this change (approved, `lane/loop-host`):

> The play SHALL export `LAGRANGE_TEST_DATABASE_URL`,
> `ecto://<account>@localhost/lagrange_test_<account>?socket_dir=/var/run/postgresql`,
> to the account's SSH sessions, non-interactive commands included, and to
> its `systemd --user` manager, and SHALL write no password anywhere.

Design D5a repeats it: an `sshd` drop-in with one `Match User` block per
account holding `SetEnv LAGRANGE_TEST_DATABASE_URL=<url>`, and an
`environment.d` file for the user manager.

`testing/FR-1107` of `run-every-gate-in-one-reference-environment`
(approved, `draft/stability`):

> A gate run gets every service from the test kit and nowhere else. With
> `GATEHOUSE_HERMETIC=1` the kit starts its own PostgreSQL and object store
> containers on ports Docker picks and ignores every host variable that
> names a server, endpoint, credential or database URL.

That change's proposal names this one as a conflict: a host variable that
names a database is a second database path, which caused failures in
`TunedSettings` and in `CREATEROLE` on 2026-11-07 (the kit's server is
tuned and superuser; a peer-authenticated account role is neither).

## Why the loop cannot satisfy it

Both requirements cannot hold on one machine. FR-252 makes the host
export a URL for a suite to read; FR-1107 makes every gate lane ignore
such a URL and start `lagrange-test-pg` (and, through
`LagrangeTestKit.ObjectStore`, `lagrange-test-garage`) itself. With the
export, the variable is dead weight under a gate lane and a hazard under
a bare `mix test`, where `testing/FR-063` still lets a named server win.

Under FR-1107 the only thing a loop account needs for its test services is
a Docker engine it can reach. FR-252 and the probe row of `FR-251/S5` grade
the wrong thing. The same removal also deletes FR-252's open risk, the
per-account test database naming (`lagrange_test_<account>`), because no
test database is named on the host any more.

## Fault layer

Spec

The export is a requirement of this change's own delta and a design
decision (D5a); no task can implement it without contradicting an
approved change.

## Proposed replacement

`specs/deployment/spec.md`, `deployment/FR-252` becomes (S1 to S3 keep
their ids and their test file `test/host_loop_molecule_test.exs`):

```markdown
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
other variable that names a test database, object store or server, to
SSH sessions, to a `systemd --user` manager or in any file it writes, and
SHALL create no test database, test role or test cluster. The test kit's
containers `lagrange-test-pg` and `lagrange-test-garage` SHALL start and
answer under each account's rootless `dockerd` with the kit's own
arguments, unweakened. The account's database role keeps only the rights
of `deployment/FR-249`.
```

with S1 an account has its own rootless dockerd (groups without
`docker`, `name=rootless` in the security options, `docker_host` in the
profile, disjoint subordinate ranges, `changed=0` on the second run), S2
the kit's containers run under rootless (`SHOW fsync` off,
`shared_buffers` 256MB, a tmpfs data directory, ports bound to
`127.0.0.1`, `pg_isready` and the object store answering), and S3 no
root-equivalent path and no named test server (no member of `docker`,
neither system unit enabled, `printenv` empty, no `setenv` line in
`sshd -T`, no file naming the variable).

Also, `deployment/FR-251`: the `LAGRANGE_TEST_DATABASE_URL` row and the
`docker: true` row become one row, `docker info` as each account with the
profile's `docker_host` reporting `rootless`, plus a `warn` when an
account's SSH environment holds `LAGRANGE_TEST_DATABASE_URL`;
`FR-251/S5` grades both. `deployment/FR-250` writes `docker_host` into
the host profile. `deployment/FR-247` has no `docker:` key in the
account row.

Dependency: `docker_host` is a new key of the host profile that
`coding-loop/FR-140` defines and `Lagrange.Loop.HostProfile` reads with
a closed key list. Task 4.4 adds the key and has the loop pass it as
`DOCKER_HOST`; if FR-140 lists the keys, task 4.4 writes a second SCR on
it and stops.

`design.md`: D5a is replaced by "Test services come only from the kit's
containers, through a rootless engine per account"; the Context row, the
Enforcement bullet, Migration and Risks follow. `tasks.md`: 3.5 is
rewritten for rootless, 3.6 (the kit under rootless, including the tuned
PostgreSQL flags and the port binding) and 4.4 (`docker_host`) are new,
and 5.1, 8.1 and 9.1 follow.

## Behavior change?

**YES**

The converge no longer exports a variable, and it now installs Docker's
engine packages from Docker's apt repository and runs one rootless
`dockerd` per loop account, which the proposal's Non-Goals excluded
("Docker. Its group is root-equivalent ... the converge installs
nothing"). A person decides both. The engine is needed because the kit's
containers are the only test services, and the owner's rule is that a
server's setup is fully covered by platform tooling with nothing done by
hand. No account joins the group `docker`; no account gains root.

Cost the owner accepts with the choice: each account holds a second
daemon, a subordinate id range and a user unit; the kit runs on a
slower network path than rootful Docker (rootlesskit's port driver); and
task 3.6 may find that a kit flag does not work under rootless, in which
case an SCR on `testing/FR-1107` follows and nothing is weakened here.

Left open, owned by the other change: `run-every-gate-in-one-reference-environment`
task 5.1 expects "D5a's mechanism" to carry `GATEHOUSE_REFERENCE=1`. This
SCR removes that mechanism with the export. If the marker is still wanted
on a loop host, it comes back as one `SetEnv` line in a requirement
that change or a later one decides; it is not carried here.

## Blast radius

coupled
Capabilities affected: deployment, testing

## Downstream regeneration required

- [ ] contract.yaml: none (scenario ids and test files of `FR-251` and `FR-252` are unchanged)
- [x] specs/deployment/spec.md (`FR-247`, `FR-251`, `FR-252`; applied on `lane/loop-host` with this SCR, reverted by reverting that commit if rejected)
- [x] design.md (D5a, D5, Enforcement, Migration, Risks)
- [x] tasks.md (3.5 rewritten, 3.6 and 4.4 new, 5.1, 8.1, 9.1) and proposal.md
- [ ] tests for `deployment/FR-251/S5`, `deployment/FR-252/S1` to `S3` (written by tasks 3.5, 3.6 and 5.1)
- [ ] `coding-loop/FR-140`: only if task 4.4 finds its key list closed (a second SCR, written then)
- [ ] `run-every-gate-in-one-reference-environment` task 5.1 (its owner)

## Alternatives considered

- Keep the export and have the kit ignore it under `GATEHOUSE_HERMETIC=1`.
  Rejected: it is what `testing/FR-1107` already does, and a variable
  that every lane ignores and that a bare `mix test` obeys is the second
  database path that change removes.
- Carry `GATEHOUSE_REFERENCE=1` in D5a's `SetEnv` mechanism instead, as
  the other change's task 5.1 proposes. Not taken here: the owner asked
  to drop the export, not to repurpose it, and the marker belongs to the
  change that reads it.
- Leave Docker as a person's act (`usermod -aG docker`), as the other
  change's Non-Goals say. Rejected: it is a hand step on every new
  account, which is the failure the owner named.
- Install Ubuntu's `docker.io` and put every loop account in the group
  `docker` (this SCR's first proposal). Rejected by the owner on
  2026-11-07: the group is root-equivalent, and these accounts run
  agents.
- One rootful `dockerd` behind a socket proxy that allows only the
  kit's calls. Not taken: a second daemon and a second policy to keep,
  with the engine still running as root.
- Rootless Docker for the loop host as a later change, with the group
  now. Rejected: it ships a root-equivalent grant first.

## Owner decision

Owner decision, 2026-11-07, chosen through AskUserQuestion: rootless
Docker per loop account, not the docker group. Reason given: the docker
group is root-equivalent. This is the owner's choice of the approach
this SCR proposes; the SCR's own status below stays `proposed` until the
coordinator accepts it.

## Decision

<!-- Left empty until the person decides. -->

By:
Date:
Rationale:
