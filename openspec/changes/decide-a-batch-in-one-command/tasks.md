## 1. The gate takes the approval of several changes

- [x] 1.1 Write `verification/FR-9170/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_replay_test.exs`; S1 is red on the base. Then add `Gatehouse.OpenSpec.ApproveReplay.staged/2` and answer with it from `Gatehouse.OpenSpec.readonly_written/3`. Verify the three and S1 to S4 of `verification/FR-9156`. Fault-injection plan: compare the paths and not the content; S2 catches it. {tokens: 60000} {tier: deep}
  Fault-injection: `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve_replay.ex` -- `staged/2` compares the paths and not the content.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_replay_test.exs:147` -- "is refused whole over one more line or one more file" (`verification/FR-9170/S2`).
- [x] 1.2 Write `verification/FR-9171/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/proposed_contract_amendment_test.exs`; S1 is red on the base. Then let `Gatehouse.OpenSpec.ProposedContract` leave out rows equal to the approved contract's. Fault-injection plan: compare the id alone; S2 catches it. {tokens: 25000} {tier: standard}
  Fault-injection: `packages/gatehouse_openspec/lib/gatehouse/open_spec/proposed_contract.ex` -- `unapproved/3` compares the id alone.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/proposed_contract_amendment_test.exs:48` -- "a moved approved row and a new row in contract/ are each named" (`verification/FR-9171/S2`).
- [x] 1.3 Write `verification/FR-9172/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_batch_commit_test.exs` over a real repository with a commit hook; then add the first commit of the proposals and the gate of `--check` to `Gatehouse.OpenSpec.Approve`. Fault-injection plan: check each change on a clone of its own; S2 catches it. {after: 1.1} {tokens: 90000} {tier: deep}
  Fault-injection: `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex` -- `--check` rehearses each change on a clone of its own.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_batch_commit_test.exs:111` -- "--check names the refusal of a gate that is red for both together" (`verification/FR-9172/S2`).

## 2. The runbook

- [x] 2.1 Write `coding-loop/FR-2163/S1` to `S4` first in `packages/gatehouse/test/gatehouse/person_runbook_batch_test.exs`; then add the kinds `approve` and `instruct`, `--dry-run` and the skip to `Gatehouse.Person.Runbook` and `mix gatehouse.person`, also for `run CHANGE` and the queue. Fault-injection plan: run the dry run in the runbook's own directory; S2 catches it. {after: 1.3} {tokens: 80000} {tier: deep}
  Fault-injection: `packages/gatehouse/lib/gatehouse/person/runbook.ex` -- the dry run runs in the runbook's own directory.
  Caught-by: `packages/gatehouse/test/gatehouse/person_runbook_batch_test.exs:154` -- "a rehearsal names the red step and leaves the directory" (`coding-loop/FR-2163/S2`).
- [x] 2.2 {no-behavior: skill text} In the orchestrator skill's `references/person-gated.md`, or the file that holds the person's steps, say: a decision of the person is a runbook with `--dry-run` first, never a shell file. Verify the skill's evals still pass. {after: 2.1} {tokens: 8000} {tier: standard}

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate decide-a-batch-in-one-command --strict`; each exits 0. {after: 2.2} {tokens: 10000} {tier: standard}
