## Why

The first `prepush` on the server `dev1` (Ubuntu, 16 cpu, PostgreSQL 18)
took several 25-minute rounds to go green on 2026-11-07, while the Mac
was green throughout. The suites did not fail because the code was
wrong on the server. They gave a different answer because they read the
machine they ran on. Each cause below was reported by the person who ran
those rounds; none is yet a `MEASURED` row (task 6.1 records them).

- **Tests relied on ambient Mac services.**
  - A development Garage object store on `127.0.0.1:9002`. The kit's
    `LagrangeTestKit.ObjectStore.plan/3` uses a store that answers on that
    port before it starts its own container
    (`packages/lagrange_test_kit/lib/lagrange_test_kit/object_store.ex:36`),
    so the `web_kit` export tests got `econnrefused` on a host with none.
  - A Homebrew PostgreSQL on 5432 with `postgres:postgres`. The
    `lagrange_loop` and `lagrange_resource` test configs build their
    repo URL from `localhost:5432` and that login
    (`packages/lagrange_loop/config/config.exs:9`,
    `packages/lagrange_resource/config/config.exs:24`).
  - Test databases that were already migrated. A database that exists
    never compiles its migrations again, so a migration that warns on
    compile was silent on the Mac and loud on the server.
  - Tools installed by hand: `uv`, the `openspec` CLI, `age` and `sops`.
- **A host environment variable made a second database path.**
  `LAGRANGE_TEST_DATABASE_URL` sent a suite to a server other than the
  kit's tuned container (`fsync` off, superuser). It caused failures in
  `TunedSettings` and in `CREATEROLE`, which passed on the kit's server.

The rounds that remain (a fail-fast `affected` showing one failure per
round, races that need 16 cpus, rules that landed on a violating tree)
belong to `report-every-failure-in-one-run` and
`turn-each-fixed-failure-into-a-guard`. This change makes the machine
stop being an input.

## What Changes

- **A gate run gets every service from the test kit and nowhere else**
  (`testing/FR-1107`). With `GATEHOUSE_HERMETIC=1`, which every gate
  lane sets, the kit starts its own PostgreSQL and object store
  containers on ports Docker picks, probes no fixed port, and ignores
  every host variable that names a server, endpoint, credential or
  database URL, saying which it ignored. A bare `mix test` keeps the
  named-server escape of `testing/FR-063` for a developer with no Docker.
- **A source rule refuses a fixed address or login in a package's test
  setup** (`gates/FR-015`). `Gatehouse.SourceRules.AmbientServices`
  fails a loopback host with a port, an inline database login, or a read
  of a service variable in a package's test config, test helper or
  `test/support`, outside the kit. The change fixes the existing hits in
  the same diff.
- **A doctor names everything the machine lacks before the gates run**
  (`gates/FR-016`). `mix gatehouse.doctor` checks the `mise.toml` pins,
  Docker for the current user (naming the group when the socket refuses)
  and the ports the gate binds, lists every problem at once as "missing
  X, install with Y", and ends `environment` before any step starts.
- **The reference machine's verdict is the record for `main`**
  (`gates/FR-017`). A machine that sets `GATEHOUSE_REFERENCE=1` runs the
  full run of `gates/FR-010` from a clone of the head in an empty
  directory, with a test server of its own and no recorded pass, after
  the doctor, and stamps the note `reference`. A `prepush` pass anywhere
  else is recorded `advisory`; the push stays allowed.
- **A nightly run covers everything once a day** (`gates/FR-018`). The
  same runner starts a reference run at the newest head of `main` once
  per UTC day, running every step and every package, seed-repeat
  included, and keeping going.

## Already Covered, Not Repeated

- `converge-a-loop-host-in-one-command` (`lane/loop-host`, approved)
  owns what makes a loop host: the `mise.toml` pins installed for every
  account (`deployment/FR-248`), `mix host.probe --loop`
  (`deployment/FR-251`) and `tools:` on `Gatehouse.Step` with the
  `environment` outcome naming a missing executable (`testing/FR-1106`).
  This change adds only what those do not check: the gate-side doctor for
  a machine that is not a loop host, the Docker group, free ports, and
  the version of a tool (`FR-1106` checks it is on `PATH`).
  **Conflict:** its `deployment/FR-252` and design D5a export
  `LAGRANGE_TEST_DATABASE_URL` and give each account `CREATEDB` for the
  suites. Under `testing/FR-1107` no suite reads a host database, so that
  export is dropped and D5a's mechanism carries `GATEHOUSE_REFERENCE=1`
  instead (task 5.1 amends that change; it is not edited here).
- `check-docker-before-the-docker-tier` probes that the Docker VM answers
  before a Docker lane starts. The doctor calls the same probe and adds
  only the group diagnosis and the other checks.
- `block-the-next-landing-on-a-red-full-run` owns the post-push full run,
  its note and the block (`gates/FR-010`, `FR-011`). This change fixes
  where that run starts from and what stamps its note; it adds no second
  runner.
- `speed-up-the-dev-loop`, `spend-fewer-heavy-runs`, `slim-the-docker-tier`
  and `share-the-machine-between-heavy-runs-and-agents` make runs cheaper
  and fairer. None says which machine's answer counts.
- `route-each-task-to-the-platforms-command` (`lane/task-routing`)
  gives `verification/FR-1157`: a diff that adds a source rule is judged
  on the whole tree. `gates/FR-015` relies on it and restates nothing.
- `keep-one-flake-ledger-and-owned-quarantines`,
  `name-the-load-flakes-and-fix-them-at-their-causes` and
  `learn-agent-practices-from-run-metrics` own flakes and run metrics.
  Nothing here touches them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1107`.
- `gates`: adds `gates/FR-015` to `gates/FR-018`. `gates` is created by
  `split-the-testing-capability`; ids were allocated 2026-11-07 above the
  highest id any local branch holds.

## Non-Goals

- Making a Mac run slower or refusing it. A Mac verdict is advisory and a
  push from it is allowed.
- Provisioning the reference machine. `converge-a-loop-host-in-one-command`
  does; this change reads its marker.
- Adding Docker to the `docker` group. That group is root-equivalent; the
  doctor prints the command and a person runs it.
- Removing the developer fallback of `testing/FR-063` (`DATABASE_URL` for a
  bare `mix test` on a machine with no Docker).
- Simulating a slower database or more cpus on a small machine. The
  reference machine supplies them; varying schedulers is
  `report-every-failure-in-one-run`.
- Test bodies that hold a port number as data (a credentials fixture). The
  rule reads setup files only.

## Assumptions

- `converge-a-loop-host-in-one-command` and
  `route-each-task-to-the-platforms-command` are not on `lane/land-2`;
  their ids and text were read from `lane/loop-host` and `lane/task-routing`.
  Tasks 3 and 4 wait for `gates/FR-010` and `testing/FR-1106` to land.
- The reference machine's accounts can run Docker (`docker: true` in the
  loop host declaration), which `deployment/FR-251` may check.
- Docker on the reference machine can start `lagrange-test-pg` and the
  object store image pinned in `services.env`.

## Impact

- `packages/lagrange_test_kit`: `LagrangeTestKit.Hermetic` (new),
  `ObjectStore.plan/3`, `Database.open/3`, `Bucket.connection/2`.
- `packages/gatehouse`: `Gatehouse.Doctor`, `mix gatehouse.doctor`,
  `Gatehouse.SourceRules.AmbientServices`, the lane and repeat
  environments, the `advisory` stamp in the prepush record.
- `packages/lagrange_loop` and `ops`: the nightly trigger and the
  reference stamp in the runner of `gates/FR-010` (`Ops.FullRun`).
- `packages/lagrange_loop/config/config.exs`,
  `packages/lagrange_resource/config/config.exs`: the host reads leave.
- `ops/lib/gates.ex` and `.gatehouse.exs`: the `doctor` step and the rule
  module.
- `docs/agents/testing-runs.md`: one paragraph on the reference machine.

## Metric

- Rounds to green on a new host, counted from the first reference run:
  2026-11-07 on `dev1`, several, reported and not measured. Target: one
  round, because the doctor and the hermetic kit leave no ambient cause.
- Ambient hits in package test setup: not measured yet (task 2.1 counts
  them before it fixes them). Target: zero, held by the rule.
