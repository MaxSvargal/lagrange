## ADDED Requirements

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
