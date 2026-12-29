# staging-deploy Specification

## Purpose
The loop's staging deploy: building and installing a release, rolling back a failure and holding further deploys.

## Requirements

### Requirement: `coding-loop/FR-398` - the staging deploy builds and installs a release

When `loop: [staging: [release: [row: ROW, dir: DIR]]]` is set, the staging
deploy of `coding-loop/FR-045` SHALL run, in the clean scratch worktree at H
with `GATEHOUSE_ACTOR=runner` and the `env:` pairs of the setting, the
`build:` argv (default `mix release --overwrite`), then `sudo -n
/usr/local/sbin/lagrange-serve ROW DIR` with DIR resolved in that worktree,
in place of `mix host.deploy --host HOST --json`. Every other rule of
`coding-loop/FR-045` SHALL hold, and the annotated tag SHALL carry the digest
H.

#### Scenario: the loop builds and installs without a product script {#coding-loop/FR-398/S1}

- GIVEN `staging: [host: "dev", release: [row: "app", dir: "_build/prod/rel/app", env: [{"MIX_ENV", "prod"}]]]` and a stable head H
- WHEN the watch deploys
- THEN the build runs at H with `MIX_ENV=prod`, then `lagrange-serve app` runs on the absolute release path inside the worktree, `refs/deploy/staging` moves to H and the tag says `digest: H`

#### Scenario: a custom build argv replaces the default {#coding-loop/FR-398/S2}

- GIVEN the config of S1 with `build: ["mix", "do", "deps.get", "+", "release"]`
- WHEN the watch deploys
- THEN that argv runs in place of `mix release --overwrite`

### Requirement: `coding-loop/FR-399` - a failed build or install holds staging without a rollback

A build that exits non-zero SHALL fail the deploy before `lagrange-serve`
runs. A `lagrange-serve` that exits non-zero SHALL fail the deploy. Either
failure SHALL set the hold `staging` (`coding-loop/FR-046`) with the failing
step's name and last lines, SHALL leave `refs/deploy/staging` unchanged and
SHALL NOT run `mix host.rollback`, because `lagrange-serve` swaps the previous
release back on a failed probe (`deployment/FR-346`).

#### Scenario: a failing build never installs {#coding-loop/FR-399/S1}

- GIVEN the config of `coding-loop/FR-398/S1` and a build that exits 1
- WHEN the watch deploys
- THEN `lagrange-serve` is not run, the hold `staging` is set naming the build step and the ref stays

#### Scenario: a failing install holds without a rollback {#coding-loop/FR-399/S2}

- GIVEN the config of `coding-loop/FR-398/S1` and a `lagrange-serve` that exits 1
- WHEN the watch deploys
- THEN no rollback runs, the hold `staging` is set naming the serve step and the ref stays

### Requirement: `coding-loop/FR-400` - the release setting refuses what cannot deploy

`Lagrange.Loop.Config` SHALL raise an `ArgumentError` naming the key for a
`staging: [release:]` that is set together with `deploy:`, lacks `row:` or
`dir:`, has a `row:` that is not a lowercase account name (letters, digits and
`-`, starting with a letter), has a `dir:` that is absolute or contains `..`,
or has a `build:` or `env:` of the wrong shape.

#### Scenario: release and deploy together are refused {#coding-loop/FR-400/S1}

- GIVEN `staging: [release: [row: "app", dir: "rel"], deploy: ["true"]]`
- WHEN the loop config is validated
- THEN it raises naming both keys

#### Scenario: a dir leaving the worktree is refused {#coding-loop/FR-400/S2}

- GIVEN `staging: [release: [row: "app", dir: "../rel"]]` or an absolute `dir:`
- WHEN the loop config is validated
- THEN it raises naming `dir:`

### Requirement: `coding-loop/FR-320` - the staging gate prepares its scratch worktree and records no verdict for a run that graded nothing

Before `prepush` runs in the scratch worktree of `coding-loop/FR-045`, the
runner SHALL prepare that worktree as it prepares a loop worktree: the
product's `assets/node_modules`, then `mix deps.get`, `mix compile` and
`mix gatehouse.githooks` under `MIX_ENV=test`. When the preparation fails,
or the `prepush` run names no failing step (it ended before any step ran, or
ended `environment` per `testing/FR-1059`), the runner SHALL record no
verdict for the head's tree, SHALL record a `staging_not_graded` event with
the commit and the reason, and the watch SHALL wait with that reason, naming
the failed command and its output's last line. The next try of the same head
SHALL come no sooner than 5 minutes after the last one, doubling with each
further try up to 60 minutes. Such a wait SHALL set no hold and open no
inbox item.

#### Scenario: a fresh scratch worktree is prepared {#coding-loop/FR-320/S1}
- **GIVEN** a head with no `prepush` verdict and no scratch worktree, and a gate that fails before any step when `deps/` is absent
- **WHEN** the watch reads the base
- **THEN** `mix deps.get`, `mix compile` and `mix gatehouse.githooks` run under `MIX_ENV=test` in the scratch worktree before the gate, the `ok` verdict is recorded and the head deploys

#### Scenario: a failed preparation {#coding-loop/FR-320/S2}
- **GIVEN** a head with no `prepush` verdict and a `mix deps.get` that exits 1
- **WHEN** the watch reads the base, then again a minute later, then six minutes after the first read
- **THEN** the first read waits naming `mix deps.get` and its last line with no verdict, hold or item; the second runs nothing and names the next try; the third prepares, grades and deploys

#### Scenario: a gate run that ends before any step {#coding-loop/FR-320/S3}
- **GIVEN** a prepared scratch worktree whose gate exits 1 printing no step
- **WHEN** the watch reads the base
- **THEN** no verdict is recorded and the wait names "before any step" and the gate's last line

### Requirement: `coding-loop/FR-309` - the staging deploy runs the product's command

When `loop: [staging: [deploy: ARGV]]` is set, the staging deploy of
`coding-loop/FR-045` SHALL run ARGV in the clean scratch worktree at H with
`GATEHOUSE_ACTOR=runner` in place of `mix host.deploy --host HOST --json`, and
every other rule of `coding-loop/FR-045` SHALL hold. Exit 0 SHALL count as a
deployed release; any other exit SHALL fail the deploy without a rollback and
set the hold `staging` (`coding-loop/FR-046`). The tag SHALL carry the digest
from the command's last output line when it reads `digest VALUE`, else
`digest: none`.

#### Scenario: the product's command deploys {#coding-loop/FR-309/S1}

- GIVEN `staging: [host: "dev", deploy: ["sh", "scripts/staging-deploy.sh"]]` and a stable head H
- WHEN the watch deploys
- THEN the script runs at H in a clean worktree, `refs/deploy/staging` moves to H and the tag says `digest: none`

#### Scenario: a failing command holds staging without rollback {#coding-loop/FR-309/S2}

- GIVEN the config of S1 and a script that exits 1
- WHEN the watch deploys
- THEN no rollback runs, the hold `staging` is set and the ref stays

### Requirement: `coding-loop/FR-045` - the loop deploys a stable base to staging

When `loop: [staging: [host:]]` names a host from the product's host
inventory, the watch SHALL deploy the base head H to that host when H is
stable: the `prepush` gate passed on H's tree, read from the verdict
record keyed by tree hash (`testing/FR-1034`, written at landing by
`coding-loop/FR-032`), or run in a scratch worktree at H when the record
holds no `prepush` verdict for that tree, its verdict then written to
the same record; no hold on the base and no
revert started and not yet landed (`coding-loop/FR-044`); no landing in
progress; at least one change landed since the commit
`refs/deploy/staging` names, or that ref absent; and no landing within
the last `quiet_minutes` (default 30). The deploy SHALL run `mix
host.deploy --host HOST --json` with `GATEHOUSE_ACTOR=runner` in a clean
scratch worktree checked out at H, then each command of `smoke:`
(default none) in order. When both pass, the runner SHALL move
`refs/deploy/staging` to H and create an annotated tag
`staging-YYYY-MM-DD-N` (N counting that day's staging deploys from 1)
on H whose message holds H, the release's content digest, the changes
landed since the previous staging deploy and each smoke command's exit.
The ref and the tag SHALL be pushed only when `push: true`. With no
`host:` the watch SHALL deploy nothing. `mix lagrange.loop deploy
--staging` and the loop's MCP tool `deploy` SHALL run the same deploy
out of turn, for the person or under `--by orchestrator`
(`coding-loop/FR-009`): it SHALL skip only the quiet window, SHALL
refuse, naming the rule, a head that fails any other condition above,
the hold `staging` included (`coding-loop/FR-046`), and the tag's
message SHALL name who called it.

#### Scenario: a quiet green base {#coding-loop/FR-045/S1}
- **GIVEN** `staging: [host: :staging, quiet_minutes: 30]`, a base head H recorded green on `prepush` 31 minutes ago, one change landed since `refs/deploy/staging`, and no loop landing
- **WHEN** the watch reads the base
- **THEN** a scripted `mix host.deploy` receives `--host staging --json` in a clean worktree at H, `refs/deploy/staging` names H, and tag `staging-YYYY-MM-DD-1` on H names the digest and the landed change

#### Scenario: a landing inside the quiet window {#coding-loop/FR-045/S2}
- **GIVEN** the setup of S1, with the last landing 10 minutes ago
- **WHEN** the watch reads the base
- **THEN** no deploy runs, and the watch deploys once 30 minutes have passed since that landing with no new one

#### Scenario: nothing new since the last deploy {#coding-loop/FR-045/S3}
- **GIVEN** `refs/deploy/staging` names the base head
- **WHEN** the watch reads the base
- **THEN** no deploy runs

#### Scenario: a head not graded on prepush {#coding-loop/FR-045/S4}
- **GIVEN** a base head a person pushed, with no recorded landing
- **WHEN** the watch reads the base after the quiet window
- **THEN** `prepush` runs in a scratch worktree at that head before any deploy, and a red `prepush` deploys nothing

#### Scenario: staging off {#coding-loop/FR-045/S5}
- **GIVEN** no `staging: [host:]`
- **WHEN** a change lands and the quiet window passes
- **THEN** no deploy runs and no `staging-` tag exists

#### Scenario: a deploy out of turn {#coding-loop/FR-045/S6}
- **GIVEN** the setup of S1, with the last landing 10 minutes ago
- **WHEN** a chat calls `deploy --staging --by orchestrator`
- **THEN** a scripted `mix host.deploy` receives `--host staging --json` in a clean worktree at H, and the tag on H names the orchestrator as the caller

#### Scenario: out of turn under a hold {#coding-loop/FR-045/S7}
- **GIVEN** the setup of S1 and the hold `staging` set
- **WHEN** a chat calls `deploy --staging`
- **THEN** it is refused naming the hold, and no deploy runs

### Requirement: `coding-loop/FR-046` - a failed staging deploy rolls back and holds deploys

When `mix host.deploy` exits 1, the previous release still serves
(`deployment/FR-026`), and the runner SHALL NOT roll back. When it exits
3, or a smoke command fails, the runner SHALL run `mix host.rollback
--host HOST`. In every failure the runner SHALL leave
`refs/deploy/staging` and the tags unchanged, set a hold named
`staging` (`coding-loop/FR-011`) that stops staging deploys and nothing
else, and open one item for the orchestrator (`coding-loop/FR-054`) with
the commit, the failing step, its output's last lines and the
rollback's result; a staging failure SHALL NOT be an escalation item.
`mix lagrange.loop pause --staging` SHALL set the same hold, and
`resume --staging` SHALL lift it, each for the person or under `--by
orchestrator`.

#### Scenario: a failed smoke {#coding-loop/FR-046/S1}
- **GIVEN** a stable base and a smoke command that fails
- **WHEN** the deploy runs
- **THEN** `mix host.rollback --host staging` runs, `refs/deploy/staging` is unchanged, the hold `staging` is set, the orchestrator's inbox holds one item with the command and its output, `on_wait` did not run, and loops keep running

#### Scenario: a failed cutover {#coding-loop/FR-046/S2}
- **WHEN** a scripted `mix host.deploy` exits 1
- **THEN** no rollback runs, the hold `staging` is set, and the next stable base deploys nothing until `resume --staging`

#### Scenario: the orchestrator lifts the hold {#coding-loop/FR-046/S3}
- **GIVEN** the hold `staging` set by a failed smoke, and a later stable base
- **WHEN** a chat calls `resume --staging --by orchestrator`
- **THEN** the hold is gone, `log` names the orchestrator as the one who lifted it, and the next watch deploys the stable base

### Requirement: `coding-loop/FR-1987` - a staging release is skipped where the host serves nothing

With `loop: [staging: [release: [...]]]` set and no `/usr/local/sbin/lagrange-serve` on the machine, the staging deploy of `coding-loop/FR-045` SHALL return `:off` before the stability check, any prepush, build or hold.

#### Scenario: a host without the serve script {#coding-loop/FR-1987/S1}
- **GIVEN** a release staging setting, a stable head and no `lagrange-serve` on the machine
- **WHEN** the watch ticks
- **THEN** staging is `:off`, no command runs and no hold is set

### Requirement: `coding-loop/FR-602` - a host prepush row with status green stages main

The staging of `coding-loop/FR-361` SHALL take a `prepush` row of the host's
verdict stream as passed when its status is `green` or `ok`, and SHALL treat
any other status as not passed. Every reader in `lagrange_loop` that decides
whether a verdict row passed SHALL decide it by the one predicate
`Lagrange.Loop.Verdicts.passed?/1`.

#### Scenario: a row as the host writes it deploys {#coding-loop/FR-602/S1}
- **GIVEN** a product with `staging: [deploy: ARGV]` and no hold, and a verdict row `{"row":"verdict","gate":"prepush","status":"green","exit":0}` for main at C, as `lagrange-verdict end prepush C RUN 0` writes it
- **WHEN** `Lagrange.Loop.Staging.from_verdict/3` reads that row
- **THEN** the deploy runs once for C and a `serve` verdict row names C

#### Scenario: a red or cancelled row waits {#coding-loop/FR-602/S2}
- **GIVEN** the same product and a host verdict row for main at C with status `red`, and another with status `cancelled`
- **WHEN** `from_verdict/3` reads each row
- **THEN** no deploy runs and the result is `{:waiting, _}`
