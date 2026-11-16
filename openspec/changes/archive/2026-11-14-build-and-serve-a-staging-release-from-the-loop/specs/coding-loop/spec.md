## ADDED Requirements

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
