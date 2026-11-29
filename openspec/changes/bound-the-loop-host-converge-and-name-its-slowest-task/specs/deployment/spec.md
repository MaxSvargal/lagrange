## ADDED Requirements

### Requirement: `deployment/FR-577` - the share walk skips rebuildable caches and stops at a time bound

The loop play's sharing task (`deployment/FR-524`, `deployment/FR-564`) SHALL NOT descend into a directory named `_build`, `deps` or `node_modules` below a checkout. It SHALL still apply the unshared test of `deployment/FR-414` to that directory itself and repair it, so the cache root is in the loop group and set-group-ID, and every entry created below it inherits the group (the loop writes under `UMask=0002`, `deployment/FR-565`). The task SHALL run under a time bound, the role variable `lagrange_loop_share_seconds` (default 900). When the bound passes, it SHALL stop the walk, print `warning: the share of PATH stopped after N s at DIR; the next converge goes on`, and let the play go on as a failed repair does (`deployment/FR-526`). Entries repaired before the stop SHALL stay repaired. A host that needs the caches shared SHALL be able to set `lagrange_loop_share_caches: true`, which walks them.

#### Scenario: a cache is tested at its root and not read below it {#deployment/FR-577/S1}
- **GIVEN** a converged host with pool users and a checkout holding `_build/dev/lib/x/ebin/x.beam`, `deps/y/z.ex` and `node_modules/m/i.js`, each file `0644`, and each of the three directories `0755` in the account's group, plus a `find` wrapper that logs each call
- **WHEN** the loop play converges
- **THEN** the three cache directories are in the loop group and `2775`, the three files stay `0644` and in the account's group, and the task reports `changed` with 3 repaired entries

#### Scenario: a source file next to a cache is still repaired {#deployment/FR-577/S2}
- **GIVEN** the host of S1 and a file `lib/a.ex` of mode `0644` below the checkout, and `lagrange_loop_share_caches: true` in a second run
- **WHEN** the loop play converges once with the default and once with the setting
- **THEN** the first run repairs `lib/a.ex` and leaves the three cache files at `0644`, and the second repairs the cache files as well

#### Scenario: a walk past its bound stops and warns {#deployment/FR-577/S3}
- **GIVEN** the host of S1 with `lagrange_loop_share_seconds: 2` and a `find` wrapper that sleeps 5 s before it walks
- **WHEN** the loop play converges
- **THEN** the play finishes with `failed=0`, the output holds `warning: the share of` with `stopped after`, and the sharing task's own wall time is under 4 s

### Requirement: `deployment/FR-578` - a converge records each task's wall time and names a slow task while it runs

Every `mix host.converge` run SHALL enable a callback that records, for each task of each host, one JSON line `{run, host, role, task, seconds, changed}` in `_build/converge/task-times.jsonl` under the product root (`LAGRANGE_TASK_TIMES` names another file). When a task has run longer than the environment variable `LAGRANGE_SLOW_TASK_SECONDS` (default 300), the converge SHALL print one `slow: ROLE : TASK has run N s` line at that moment, not after the task ends, and one more at each multiple. At the end it SHALL print the ten slowest tasks and the converge's total seconds. A recording that cannot be written SHALL warn once and SHALL NOT fail the converge.

#### Scenario: every task of a run is recorded {#deployment/FR-578/S1}
- **GIVEN** a fixture play of three tasks, one of which runs `sleep 2`, and the record file absent
- **WHEN** `mix host.converge` runs it
- **THEN** the record holds three lines for the same run id, the sleeping task's `seconds` is 2 or more, and the closing output lists the three tasks, slowest first, with the total

#### Scenario: a running slow task is named before it ends {#deployment/FR-578/S2}
- **GIVEN** a fixture play with a task that runs `sleep 6` and `LAGRANGE_SLOW_TASK_SECONDS=2`
- **WHEN** `mix host.converge` runs it with its output timestamped
- **THEN** the `slow:` line for that task appears while the task is still running (before the task's own result line), and a second `slow:` line appears at 4 s

### Requirement: `deployment/FR-579` - a converge names a task that grew and warns before its budget

For each task, a converge SHALL read the seconds of the same host, role and task in the previous run of the record (`deployment/FR-578`) and, when the task ends, print `grew: ROLE : TASK N s, was M s` if N is at least twice M and at least `LAGRANGE_GREW_SECONDS` (default 60) more. When the converge's elapsed seconds pass 80% of `LAGRANGE_CONVERGE_BUDGET` (default 5400, `0` turns it off), it SHALL print one `warn: converge at N s of B s` line naming the task then running and the three slowest so far. It SHALL NOT stop the converge for the budget; the bound that stops a task is `deployment/FR-577`'s, and the caller's `timeout` stays the caller's.

#### Scenario: a task that doubled is named {#deployment/FR-579/S1}
- **GIVEN** a record whose last run holds task `T` at 3 s, and a fixture play whose task `T` now runs 7 s, with `LAGRANGE_GREW_SECONDS=2`
- **WHEN** `mix host.converge` runs it
- **THEN** the output holds `grew: ` with `T`, `7 s` and `was 3 s`; a task at 3 s then 4 s prints no `grew:` line

#### Scenario: the budget warning comes once and the converge goes on {#deployment/FR-579/S2}
- **GIVEN** a fixture play of tasks of 3 s each and `LAGRANGE_CONVERGE_BUDGET=10`
- **WHEN** `mix host.converge` runs it
- **THEN** one `warn: converge at` line appears after 8 s, naming the running task, and the converge finishes with exit 0
