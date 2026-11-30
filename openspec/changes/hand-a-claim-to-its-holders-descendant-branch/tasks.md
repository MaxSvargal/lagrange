## 1. The inheritance rule

- [ ] 1.1 Write `coding-loop/FR-940/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/claims_inherit_test.exs` over a bare mirror and three clones; red while the take answers `{:taken, holder}`. Then add the ancestry test (`git merge-base --is-ancestor` of the mirror tip of the holder against `HEAD`) and the lease replace carrying `from` to `Lagrange.Loop.Claims` and `Gatehouse.OpenSpec.IdClaims.replace/6`. Fault-injection plan: `packages/lagrange_loop/lib/lagrange/loop/claims.ex` -- test the claim's branch name against the claimant's branch name instead of ancestry; a lane with a different name cut from the tip must fail S1. Second plan: same file -- skip the recorded `head` check; a variant with a claim `head` newer than the mirror tip must fail. {tokens: 50000}
- [ ] 1.2 Print `claim inherited from HOLDER` in `mix lagrange.loop claim` and in the task commit's claim step; oracle: S1 reads the line. Fault-injection plan: the task commit file `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex` -- drop the print; S1 must fail. {tokens: 15000}

## 2. The refusals

- [ ] 2.1 Write `coding-loop/FR-941/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/claims_inherit_refuse_test.exs`; red while a fork inherits. Then refuse with the missing count, and for `loop:`, `freeze/` and a branch the mirror lacks. Fault-injection plan: `packages/lagrange_loop/lib/lagrange/loop/claims.ex` -- use `merge-base` against the claim's recorded base instead of the holder's tip; the fork of S1 must fail. Second plan: same file -- let `freeze/` pass the prefix check; S2 must fail. {tokens: 40000}
- [ ] 2.2 Write `coding-loop/FR-941/S3` first in `packages/lagrange_loop/test/lagrange/loop/claims_inherit_race_test.exs` with a gate file that holds the second replace until the first lands (an injected hook in `IdClaims.replace/6` read from the test's application environment); red while the loser overwrites the winner. Fault-injection plan: `packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex` -- push the replace with `--force` instead of the lease; S3 must see both takes succeed and fail. {tokens: 40000}
- [ ] 2.3 Write `coding-loop/FR-941/S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/task_commit_claim_inherit_test.exs` with a remote path that does not exist; Fault-injection plan: `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex` -- treat an unreachable remote as no holder; S4 must fail on the commit made. {tokens: 20000}

## 3. Docs and gates

- [ ] 3.1 Add the rule line to `docs/agents/gates.md` ending `(check: packages/lagrange_loop/test/lagrange/loop/claims_inherit_test.exs)`; Fault-injection plan: `docs/agents/gates.md` -- delete the `(check:` tail; the doc rule step must fail. {tokens: 8000}
- [ ] 3.2 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0 {tokens: 10000}
