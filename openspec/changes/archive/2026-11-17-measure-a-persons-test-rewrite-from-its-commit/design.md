## Context

`Gatehouse.SourceRules.TestIntegrity` reads one diff per run: the work
tree against the fork point of the base (`Gatehouse.Base`). A person's
commit that rewrites a test is inside that diff for good, so each later
agent commit pays for it. The rule must measure the agent's own edits.

## Decisions

- **D1. Measure each file from its last person commit.** For a test file
  in the diff, take the last person commit (D2) in `BASE..HEAD` that
  touched it. If there is one, the file's removed and
  added assertion lines, and its "changed with no `lib/` or `priv/`
  change" judgement, come from the diff `PERSON_COMMIT..work tree` for
  that file. An agent commit after it does not move the baseline back: the range
  runs to the work tree, so the agent's own edits are measured whole.
  With no such commit the base is the baseline.
  Files are measured one by one, so one person-rewritten file does not
  soften another. The moved-assertion rule (`verification/FR-1002/S9`)
  runs over the same per-file counts. The "implementation file changed"
  test (`rewritten`) looks at the same range: an agent edit to the file
  after the person commit still needs a `lib/` or `priv/` change in
  that range.
- **D2. A person commit is recognised by its trailers, and there is
  nothing stronger to reuse.** Searched: `Gatehouse.Readonly` and
  `Gatehouse.Actor` read only `GATEHOUSE_ACTOR`, which a commit does not
  record; commits are unsigned and author and committer are the same
  identity for a person and an agent; the verdict record is local and
  keeps no actor for a commit; `verification/FR-1177` says a trailer on
  a lane branch is no proof of an approval. So the proof is the trailers
  `mix gatehouse.openspec.approve` already writes for a person:
  `Approved-By: person`, `Approval-Rule: by-name` and a non-empty
  `Person:`, all three, on a commit with one parent. `Approved-By:
  orchestrator` and `runner` do not count: the rewrite waits for a
  person. An agent could type the trailers by hand, as it can already
  unset `GATEHOUSE_ACTOR`; D3 limits the harm.
- **D3. The move of the baseline is visible.** The step prints, for each
  file it measured from a person commit, `PATH: measured from person
  commit SHA (Person)` on every run, as `warned` text never as a block,
  and the hand-back lists these lines, so the person who reviews the
  landing can see which commits carry the weight. A forged trailer shows
  there. Alternative: also require the commit not to be reachable from
  an agent session's `task_commit` (rejected: the commit has no record
  of its session).
- **D4. A new requirement, no change to `FR-1002`.** The behaviour is a
  baseline rule that `FR-1002` does not state; `FR-1002` keeps its
  scenarios. `let-an-agent-rewrite-a-test-under-review` adds
  `verification/FR-1044` and does not touch `FR-1002`; its declared
  rewrites measure from whatever baseline this change names, so the two
  compose: after a person commit, an agent's `Test-Rewrite:` trailer
  covers only the agent's later edit.

## Risks

- A person commit amended or rebased changes its sha; the rule reads the
  trailers from the commit now in the history, so nothing is stored.
- Squash or merge commits of the base into the lane: only a commit with
  one parent counts, and a commit that is not in `BASE..HEAD` is not the
  lane's.
