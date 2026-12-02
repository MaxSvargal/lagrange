## 1. The preflight refs check

- [x] 1.1 Write `testing/FR-1557/S1` to `S4` first in `packages/gatehouse/test/gatehouse/preflight_refs_test.exs` over a temporary repository holding `refs/remotes/claims/a` and `b` on blobs (`git update-ref` with a `hash-object -w` sha), a lightweight tag on a blob and a branch on a commit; red while no `refs` check exists. Then add the `refs` check to `Gatehouse.Preflight.checks/2` with one `git for-each-ref --format=%(objecttype) %(refname)`, the delete command per prefix and the `preflight: [refs: false]` skip. Fault-injection plan: `packages/gatehouse/lib/gatehouse/preflight.ex` -- count `refs/tags/` refs as stray; S3 must fail. Second plan: same file -- let the fix command run `update-ref -d` inside the check; S1 must fail on "the two refs still exist". {tokens: 40000}
- [x] 1.2 Make S2 run `git gc` over the repository after the named command and assert stderr holds no `is a blob, not a commit`; Fault-injection plan: `packages/gatehouse/lib/gatehouse/preflight.ex` -- name only the first prefix when two prefixes are stray; a second repository with `refs/claims/x` and `refs/remotes/claims/y` must fail S2. {tokens: 20000}

## 2. The no-fetch rule

- [x] 2.1 Write `coding-loop/FR-939/S1` and `S3` first in `packages/gatehouse/test/gatehouse/source_rules_claim_fetch_test.exs` with fixture files holding the fetch refspec in code and in a skill; red while no rule exists. Then add the source rule `claim_fetch` over `packages/lagrange_loop/lib`, `packages/gatehouse_openspec/lib`, the claude_plugin skills and `docs/agents/` to the project's source rules, matching a `refs/claims/` or `refs/ids/` source with a destination ref and allowing `fetch REMOTE SHA`. Fault-injection plan: the rule's matcher in `packages/gatehouse/lib/gatehouse/source_rules.ex` -- drop the `+` prefix alternative; a fixture with `+refs/claims/*:refs/remotes/claims/*` must fail S1. {tokens: 40000}
- [ ] 2.2 Write `coding-loop/FR-939/S2` in `packages/lagrange_loop/test/lagrange/loop/claims_no_ref_test.exs` with a bare mirror and a clone that lacks the claim blob; red when `read/1` or `IdClaims.info/4` leaves a ref. Fault-injection plan: `packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex` -- fetch the blob into `refs/claims-cache/ID`; S2 must fail on the ref listing. {tokens: 30000}
- [ ] 2.3 Add the rule line to `docs/agents/gates.md` ending `(check: source_rules)`; Fault-injection plan: `docs/agents/gates.md` -- delete the `(check:` tail; the doc rule step must fail. {tokens: 8000}

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0 {tokens: 10000}
