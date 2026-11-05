## 1. Declared rewrites

- [ ] 1.1 Write `verification/FR-1044/S1` to `S3` first over fixture repositories, then teach `Gatehouse.SourceRules.TestIntegrity` to read the `Test-Rewrite:` trailers of the commit message (in the `commit-msg` hook and in the background gate of `testing/FR-1033` on the made commit), report a declared file `warned`, block a trailer naming an unchanged path or no reason, and record each open item in the verdict record; verify S1 to S3, and that `verification/FR-1002/S1` to `S3` still pass; oracle: matching the trailer's path as a prefix instead of the whole path lets `test/a_test.exs` open `test/a_test.exs.bak`, and skipping the reason check passes S3's second trailer.
- [ ] 1.2 Write `verification/FR-1044/S4` to `S6` first, then add `mix gatehouse.rewrite` (list, `decide ... keep --evidence`, `decide ... restore --reason`), refusing `GATEHOUSE_ACTOR=agent` and an empty evidence, closing a `restore` item when the branch's diff against the base no longer loses the file's assertions, and make `mix gatehouse.handback` and the loop's finish refuse while an item of the branch is open; verify S4 to S6; oracle: reading the actor from the commit author instead of `GATEHOUSE_ACTOR` lets S5's agent decide, and closing an item on `restore` lets S4's hand-back pass with the weakened test.
- [ ] 1.3 {orchestrator: judge `packages/gatehouse/test/gatehouse/package_surface/classes_test.exs` as rewritten in `b94feffe`} Read the rewrite against its previous version and the `platform/FR-145` scenarios it grades, and record `keep` with that evidence or open a fix through `restore`, using `mix gatehouse.rewrite decide` once 1.2 lands; verify `mix gatehouse.rewrite` lists no open item for that file; oracle: a `keep` whose evidence names no scenario or fault is refused by the command.

## 2. Lagrange's guards

- [ ] 2.1 Write `verification/FR-1045/S2` first, then make `Gatehouse.OpenSpec.TaskLedger` apply `tick_requires:` only to a task naming a scenario id; verify S2 and that `verification/FR-1004/S2` still passes; oracle: applying the rule to every ticked task names task 2.1 in S2.
- [ ] 2.2 {person: add to `.gatehouse.exs` the `readonly:` list and `tick_requires:` of `verification/FR-1045`, as design D4 and D5 quote them} Then write `verification/FR-1045/S1` over Lagrange's own config; verify S1, and that `mix precommit` on `main` passes with the new lines; oracle: a `readonly:` glob of `openspec/changes/**/contract.yaml` also blocks S1's `proposed/contract.yaml`.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate let-an-agent-rewrite-a-test-under-review --strict`.
