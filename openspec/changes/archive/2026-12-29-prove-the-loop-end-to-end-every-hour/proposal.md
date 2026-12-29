## Why

Unit tests and affected gates pass while the real host fails, and the owner hears of it first. The owner on 2026-11-29 (translated): "we fix it for the fifth time and nothing works; our tests are trash". The breakages of the last days were each green in their own tests: the steward served no RESHER pass for days, two rehearsals shared one clone, the account pool was read once at start, and route fallbacks ran checks on 130 instead of the check host 178. Nothing exercises the whole path (loop pick, coder turn, gate on the check host, train landing, steward) on the real hosts.

The pieces to see it exist and are unconnected: the health pass (`coding-loop/FR-1616`, `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:141`) turns findings into alert items every two minutes; each stage already writes its time: a task run row, a `turn` event, a `gate_run` event with its route (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3872`), a `train_landed` event (`packages/lagrange_loop/lib/lagrange/loop/train.ex:101`) and the steward's decision log. The land store keeps each landing's lead from its queueing (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:412`), the load admission keeps a `load:` hold while this host is over its start floor (`packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:33`), and the loop_host role creates a mirror per repository row (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/mirrors.yml:11`). See design.md, Evidence.

## What Changes

- **`coding-loop/FR-1913`: an hourly end-to-end canary.** One fixed change in a dedicated canary repository is reopened every hour; the health pass reads the time of each stage (started, picked, coded, gated on the check host, landed, seen by the steward) from the records above and finds one alert `canary:STAGE` naming the first stage over its fixed bound.
- **`coding-loop/FR-1914`: host SLOs, each one number with one bound.** The longest green-to-landed lead in 24 h, the age of the oldest train entry, how long this host's start floor held turns while no gate ran on the check host, each repository's steward answers in 24 h and the sessions with no record for an hour; a breach is the alert `slo:NAME`. Free disk on 130 is the existing disk floor (`coding-loop/FR-1659`), not a second check.
- **`deployment/FR-1673`: the loop_host role runs the canary.** A role variable names the canary repository row; the role seeds its empty mirror with the fixed change, installs the hourly timer that reopens it, and passes `--canary` and `--slo` to the health pass.
- design.md holds a draft-only rule for the person: an SLO breached for 24 h stops new feature lanes until it is fixed (an error budget). It is not implemented here.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-1913`, `coding-loop/FR-1914`; both extend `coding-loop/FR-1616`.
- `deployment`: ADDED `deployment/FR-1673`; it extends `deployment/FR-1616`.

## Non-Goals

- A new alert channel, store or service: every finding is an alert item of `coding-loop/FR-1617`.
- Reading 178's CPU directly: no record of it exists on 130; the SLO reads whether gates reached it while this host held turns back.
- Making each stage pass: the alerts name the stage; the fix is its own lane.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`, `packages/lagrange_loop/lib/lagrange/loop/health_pass/canary.ex` (new), `packages/lagrange_loop/lib/lagrange/loop/health_pass/slo.ex` (new), `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` (`--canary`, `--slo`).
- `packages/lagrange_host/priv/ansible/roles/loop_host`: `tasks/hourly_canary.yml`, `files/lagrange-hourly-canary`, two unit templates, defaults, `tasks/main.yml`, `templates/lagrange-health.service.j2`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/health_pass/canary_test.exs`, `packages/lagrange_loop/test/lagrange/loop/health_pass/slo_test.exs`, `packages/lagrange_host/test/loop_host_hourly_canary_test.exs`.

The apps touched are `lagrange_loop` and `lagrange_host`; the modules are `HealthPass`, `Canary` and `Slo`.

## Consumers

- The orchestrator on 130.17.17.61, through the alert items of `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex` and `mix lagrange.loop status`.
  - Cost: one git log of the canary mirror, five reads of the loop database and one read of each land store per pass.
  - Escape hatch: an empty `lagrange_hourly_canary_repo` turns the canary off; the service without `--slo` turns the SLOs off.
- The owner, who reads the SLO numbers and decides the error-budget rule of design.md.
  - Cost: none until approved.
  - Escape hatch: the rule stays a draft section.

## Metric

| Item | Baseline (MEASURED 2026-11-29) | Target |
|---|---|---|
| End-to-end runs of the whole path on the real hosts per day | 0 | 24 |
| Host SLOs with a number and a bound that alert | 1 (disk floor) | 6 |
