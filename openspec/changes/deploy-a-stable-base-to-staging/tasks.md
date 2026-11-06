## 1. Staging deploy

- [ ] 1.1 Write `coding-loop/FR-045/S1` to `S5` first with a scripted `mix host.deploy` that records its arguments and working tree, then add `loop: [staging: [host:, quiet_minutes:, smoke:]]`, the stability rule over the recorded landings, holds, live landings and `refs/deploy/staging`, the `prepush` run in a scratch worktree for an unrecorded head, the deploy from a clean scratch worktree, the ref and the annotated tag, pushed only with `push: true`; verify S1 to S5; oracle: measuring the quiet window from the last deploy instead of the last landing deploys in S2, and trusting any recorded finish gate instead of `prepush` alone deploys a head graded only by `precommit`.
- [ ] 1.2 Add the release's content digest to `mix host.deploy --json` output, read from the build step's last line; verify that S1's tag holds the digest a scripted build printed; oracle: reading the digest from `host.status` names the previous release after a failed cutover.
- [ ] 1.3 Write `coding-loop/FR-045/S6` and `S7` first, then add `deploy --staging` as a command and MCP tool running the same stability rule without the quiet window, naming the caller in the tag; verify S6 and S7, and that S2 still passes; oracle: skipping the whole stability rule out of turn deploys under S7's hold.

## 2. Failure

- [x] 2.1 Write `coding-loop/FR-046/S1` to `S3` first, then map exit 1 to no rollback and exit 3 or a failed smoke to `mix host.rollback --host HOST`, set the hold `staging`, open one item for the orchestrator, and add `pause --staging` and `resume --staging` with `--by orchestrator`; verify S1 to S3; oracle: rolling back on exit 1 fails S2, and a hold on the whole machine stops S1's loops.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/staging_test.exs` 5 of 5; S1 at :89, S2 at :150 and :175 (exit 3), S3 at :188 through `mix lagrange.loop resume --staging --by orchestrator` and `log --staging`; decisions D1 to D5.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/staging.ex -- rollback?/1 rolls back on every failed deploy step, exit 1 included; also the failure placing a hold on `all` as well, caught at :89
  Caught-by: packages/lagrange_loop/test/lagrange/loop/staging_test.exs:150 -- "coding-loop/FR-046/S2 a failed cutover does not roll back and holds until resume"

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate deploy-a-stable-base-to-staging --strict`.
