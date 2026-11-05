## 1. Staging deploy

- [ ] 1.1 Write `coding-loop/FR-045/S1` to `S5` first with a scripted `mix host.deploy` that records its arguments and working tree, then add `loop: [staging: [host:, quiet_minutes:, smoke:]]`, the stability rule over the recorded landings, holds, live landings and `refs/deploy/staging`, the `prepush` run in a scratch worktree for an unrecorded head, the deploy from a clean scratch worktree, the ref and the annotated tag, pushed only with `push: true`; verify S1 to S5; oracle: measuring the quiet window from the last deploy instead of the last landing deploys in S2, and trusting any recorded finish gate instead of `prepush` alone deploys a head graded only by `precommit`.
- [ ] 1.2 Add the release's content digest to `mix host.deploy --json` output, read from the build step's last line; verify that S1's tag holds the digest a scripted build printed; oracle: reading the digest from `host.status` names the previous release after a failed cutover.

## 2. Failure

- [ ] 2.1 Write `coding-loop/FR-046/S1` and `S2` first, then map exit 1 to no rollback and exit 3 or a failed smoke to `mix host.rollback --host HOST`, set the hold `staging`, send one `on_wait`, and add `pause --staging` and `resume --staging`; verify S1 and S2; oracle: rolling back on exit 1 fails S2, and a hold on the whole machine stops S1's loops.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate deploy-a-stable-base-to-staging --strict`.
