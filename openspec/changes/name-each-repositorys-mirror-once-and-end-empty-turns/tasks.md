## 1. The mirror registry (target: one loop mirror per product, printed by one command)

- [ ] 1.1 Write `deployment/FR-557/S1` to `S3` first in `packages/lagrange_host/test/host_fleet_mirrors_test.exs`, with fleet rows `dev1` and `loop217` as in design D1. All are red on the base, which has no `loops:` key. Then add `loops:`, the one-loop check, `mirrors` in `derive/2`, `mix host.fleet mirrors` and the `/etc/lagrange/mirrors` task (design D1). Verify S1 to S3 and the existing fleet tests. Oracle: a fleet that lets two loop rows hold lagrange passes S1. {tokens: 60000}

## 2. Wrong-mirror pushes refused (target: 0 work pushes accepted by a mirror the loop does not read, from 13 commits and 2 approvals on 2026-11-22)

- [ ] 2.1 Write `coding-loop/FR-781/S1` to `S3` first in `packages/lagrange_host/test/loop_host_pre_receive_test.exs`, rendering the hook into a bare repository with a mirrors file naming another URL and pushing from a clone with and without `LAGRANGE_FORWARD=1`. All are red on the base. Then add the template, its task in `mirrors.yml`, the forced command's variable, and the last line in `LanePush` and the person push (design D2). Verify S1 to S3. Oracle: a hook that refuses `main` fails S2. {tokens: 60000}

## 3. Empty turns end early with a cause (target: every no-edit coder turn classified; none runs past `no_edit_minutes`)

- [ ] 3.1 Write `coding-loop/FR-782/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/empty_turn_test.exs`, with `Lagrange.Loop.ReplayCli` streams that read and run commands without editing, a fake clock, and a stubbed load reader. All are red on the base, which lets the turn run. Then add the setting, the timer in `Agent.Cli.collect/5`, the classifier and the event fields (design D3). Verify S1 to S4. Oracle: a classifier that reads the oldest result first fails S3. {tokens: 80000}

## 4. Causes in the daily figures (target: one count per cause per day)

- [ ] 4.1 Write `coding-loop/FR-783/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/gate_spend_test.exs`. Both are red on the base. Then extend `Status.gate_spend/1` and the status line (design D4). Verify S1, S2 and the existing `coding-loop/FR-527` scenarios. Oracle: a count that puts cause-less events under `no_progress` fails S2. {tokens: 20000}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate name-each-repositorys-mirror-once-and-end-empty-turns --strict`. Verify each exits 0. {tokens: 10000} {tier: gate}
