## 1. The runner

- [ ] 1.1 Write `coding-loop/FR-472/S1` to `S3` first in `packages/gatehouse/test/gatehouse/person_runbook_test.exs` with a temporary repository and a bare remote; all red on the base, which has no command. Then add `mix gatehouse.person` and its reader (design D1 to D4). Verify S1 to S3. Oracle: a runner that ignores a failed `check` pushes in S1; a commit message built without the blank-line grouping fails S3.
  Fault-injection plan: packages/gatehouse/lib/mix/tasks/gatehouse.person.ex -- go on after a step that exits non-zero
  Caught-by plan: packages/gatehouse/test/gatehouse/person_runbook_test.exs -- "a refused check stops the push"
  Fault-injection plan: packages/gatehouse/lib/mix/tasks/gatehouse.person.ex -- join the trailers to the body without a blank line
  Caught-by plan: packages/gatehouse/test/gatehouse/person_runbook_test.exs -- "trailers in one paragraph"

- [ ] 1.2 Write `coding-loop/FR-964/S1` to `S4` first in `packages/gatehouse/test/gatehouse/person_accept_test.exs` with a temporary repository, a bare remote and a fixture patch directory with a `MANIFEST`; all red on the base, which has no task. Then add `Gatehouse.PersonAccept` and `mix gatehouse.person.accept` up to the packet (design D5). Verify `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/person_accept_test.exs` passes. {after: 1.1} {tokens: 40000}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/person_accept.ex -- compare the expected tip with the local branch instead of the remote
  Caught-by plan: packages/gatehouse/test/gatehouse/person_accept_test.exs -- "a moved tip stops before anything is applied"
  Fault-injection plan: packages/gatehouse/lib/gatehouse/person_accept.ex -- skip the actor check when `--yes` is given
  Caught-by plan: packages/gatehouse/test/gatehouse/person_accept_test.exs -- "an agent actor is refused"
  Fault-injection plan: packages/gatehouse/lib/gatehouse/person_accept.ex -- check only the first staged path
  Caught-by plan: packages/gatehouse/test/gatehouse/person_accept_test.exs -- "a path outside the change directory stops it"

- [ ] 1.3 Write `coding-loop/FR-965/S1` and `S2` first in the same file; red on the base. Then add the commits per change directory, the push and the remote read-back (design D6), reusing the trailer builder of 1.1 (design D2). Verify the file passes. {after: 1.2} {tokens: 30000}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/person_accept.ex -- commit every change directory in one commit
  Caught-by plan: packages/gatehouse/test/gatehouse/person_accept_test.exs -- "two change directories give two commits and a proven push"
  Fault-injection plan: packages/gatehouse/lib/gatehouse/person_accept.ex -- trust the push exit and skip `git ls-remote`
  Caught-by plan: packages/gatehouse/test/gatehouse/person_accept_test.exs -- "a remote that does not hold the head fails"

## 2. The skill

- [ ] 2.1 After 1.3, change the orchestrator skill to name `mix gatehouse.person` for person steps and `mix gatehouse.person.accept` with its `MANIFEST` lines for acceptances, and the lane protocol's person patch text to write a `MANIFEST` beside the patches. Verify `mix gatehouse.openspec.check` passes its prompt-names check. {no-behavior: text only}

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate run-person-steps-from-a-runbook --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
- [ ] 3.2 Two weeks after 1.3 lands, count the `accept.sh` files lane reports name per day and the acceptances run through `mix gatehouse.person.accept`, and record them in design.md `## Evidence` as MEASURED against 5 scripts on 2026-11-26. {after: 3.1} {no-behavior: a measurement} {tokens: 4000}
