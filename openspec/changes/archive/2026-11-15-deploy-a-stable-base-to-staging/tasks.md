## 1. Staging deploy

- [x] 1.1 Write `coding-loop/FR-045/S1` to `S5` first with a scripted `mix host.deploy` that records its arguments and working tree, then add `loop: [staging: [host:, quiet_minutes:, smoke:]]`, the stability rule over the recorded landings, holds, live landings and `refs/deploy/staging`, the `prepush` run in a scratch worktree for an unrecorded head, the deploy from a clean scratch worktree, the ref and the annotated tag, pushed only with `push: true`; verify S1 to S5; oracle: measuring the quiet window from the last deploy instead of the last landing deploys in S2, and trusting any recorded finish gate instead of `prepush` alone deploys a head graded only by `precommit`.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/staging_test.exs` 15 of 15; S1 at :114 (the scripted deploy sees HEAD at H and a clean status), S2 at :137, S3 at :152, S4 at :163 (red, recorded, not graded twice) and :180 (green, recorded), S5 at :192; the day's counter at :203, a landing in progress at :224, an unlanded revert at :248, `push: true` at :268; decisions D6 to D10.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/staging.ex -- quiet/4 measures from the last `staging_deployed` event instead of the last landing, caught at :137; also `Verdicts.fetch/3` without the gate, trusting the `precommit` row
  Caught-by: packages/lagrange_loop/test/lagrange/loop/staging_test.exs:163 -- "coding-loop/FR-045/S4 a head not graded on prepush is graded in a scratch worktree first"
- [x] 1.2 Add the release's content digest to `mix host.deploy --json` output, read from the build step's last line; verify that S1's tag holds the digest a scripted build printed; oracle: reading the digest from `host.status` names the previous release after a failed cutover.
  Verify: `cd packages/lagrange_host && mix test test/host_deploy_digest_test.exs` 4 of 4 (a good deploy at :73, a failed cutover at :81, none printed at :94, the host half's print before activate at :102), with host_deploy_health, host_deploy_logs, host_deploy and host_report 29 of 29; S1's tag holds the digest the scripted `mix host.deploy --json` printed (`packages/lagrange_loop/test/lagrange/loop/staging_test.exs:114`); decision D11. Held: the host half's print end to end on a host runs with the Molecule turn.
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.deploy.ex -- digest/1 reads `digest VALUE` from the host's status command instead of the deploy log
  Caught-by: packages/lagrange_host/test/host_deploy_digest_test.exs:81 -- "a failed cutover names the build's digest, not the release still serving"
- [x] 1.3 Write `coding-loop/FR-045/S6` and `S7` first, then add `deploy --staging` as a command and MCP tool running the same stability rule without the quiet window, naming the caller in the tag; verify S6 and S7, and that S2 still passes; oracle: skipping the whole stability rule out of turn deploys under S7's hold.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/staging_test.exs` 30 of 30; S6 at :193 (the quiet window skipped, tag names the orchestrator, `log --staging` names it) and :215 (a head not green on `prepush` still refused), S7 at :233 (refused naming the hold, through `Staging.call/3` and `mix lagrange.loop deploy --staging --by orchestrator`); S2 at :255 still passes. The MCP tool `deploy` is the one-tool-per-command surface of `mix lagrange.loop deploy --staging`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/staging.ex -- `tick/4` skips `stable/5` entirely when out of turn, caught at :233
  Caught-by: packages/lagrange_loop/test/lagrange/loop/staging_test.exs:233 -- "coding-loop/FR-045/S7 out of turn under a hold is refused naming the hold"

## 2. Failure

- [x] 2.1 Write `coding-loop/FR-046/S1` to `S3` first, then map exit 1 to no rollback and exit 3 or a failed smoke to `mix host.rollback --host HOST`, set the hold `staging`, open one item for the orchestrator, and add `pause --staging` and `resume --staging` with `--by orchestrator`; verify S1 to S3; oracle: rolling back on exit 1 fails S2, and a hold on the whole machine stops S1's loops.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/staging_test.exs` 15 of 15, the five of FR-046 among them; S1 at :293, S2 at :354 and :379 (exit 3), S3 at :392 through `mix lagrange.loop resume --staging --by orchestrator` and `log --staging`; decisions D1 to D5.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/staging.ex -- rollback?/1 rolls back on every failed deploy step, exit 1 included; also the failure placing a hold on `all` as well, caught at :293
  Caught-by: packages/lagrange_loop/test/lagrange/loop/staging_test.exs:354 -- "coding-loop/FR-046/S2 a failed cutover does not roll back and holds until resume"

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate deploy-a-stable-base-to-staging --strict`.
  Verify: `mix precommit` exit 0, "green on base main" (complexity, deprecations, registries and rule_tests warn on rows the base already lacks); `openspec validate deploy-a-stable-base-to-staging --strict` valid.
