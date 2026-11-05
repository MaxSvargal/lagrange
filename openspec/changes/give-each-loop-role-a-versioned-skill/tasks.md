## 1. The two skills

- [x] 1.1 Review the shipped `lagrange-reviewer` against `coding-loop/FR-146` and design D2, and add its frontmatter, size, Cyrillic and reference-file assertions to `test/claude_plugin_test.exs`; verify `coding-loop/FR-146/S1` passes; oracle: renaming `references/landing.md` fails S1 naming the file.
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin_test.exs` 25 of 25. The shipped skill already meets FR-146 and design D2: `name: lagrange-reviewer`, a description with "review a hand-back" and "review this lane", 134 lines, no Cyrillic, and the three `references/` files it names exist; it needed no edit.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/references/landing.md -- renamed to land.md
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_test.exs:183 -- "coding-loop/FR-146/S1 ships named, short, in English, with every reference it names"
- [x] 1.2 Review the shipped `lagrange-lane-protocol` against `coding-loop/FR-147` and add its rule-marker assertions to `test/claude_plugin_test.exs`; verify `coding-loop/FR-147/S1` passes; oracle: deleting the `git stash` rule from a copy of `SKILL.md` fails S1 naming `git stash`.
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin_test.exs` 27 of 27. The shipped skill already meets FR-147: it names `git -C`, `--no-verify`, `git stash`, `mix gatehouse.openspec.task_commit`, English-only text, the soft share and a `## Hand-back` section, holds no Cyrillic and runs under 200 lines; it needed no edit.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md -- the `git stash` rule deleted
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_test.exs:214 -- "coding-loop/FR-147/S1 ships named, short, in English, with each rule's marker"

## 2. One task commit shape

- [x] 2.1 Write `coding-loop/FR-145/S1` and `S2` first in `test/task_commit_test.exs` over a fixture git repository, then add `Gatehouse.OpenSpec.TaskCommit` (`message/3` and the commit) reading tasks through the package's task parser, and `mix gatehouse.openspec.task_commit`; verify S1 and S2; oracle: reading the tick from the working tree instead of the index passes S2's open task when the working tree ticks it, so S2's fixture ticks it unstaged and that build fails.
  Verify: `cd packages/gatehouse_openspec && mix test test/task_commit_test.exs` 5 of 5: S1 runs the mix task in a fixture repository and compares the commit's message with `message/3`; S2 refuses `Reviewed-by: someone` and a task the staged `tasks.md` leaves open while the working tree ticks it, and HEAD does not move; nothing staged and an unknown task are refused too. Built as written, the subject fails this repository's `.githooks/commit-msg` (lowercase change id, 123 characters for this task); SCR-001 puts that to the owner.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex -- staged_tasks/3 reads tasks.md from the working tree instead of the index
  Caught-by: packages/gatehouse_openspec/test/task_commit_test.exs:84 -- "a task the staged tasks.md leaves open is named even when the working tree ticks it"

## 3. Lane-mode landing

- [ ] 3.1 Write `coding-loop/FR-145/S3` in `ops/test/lane_mode_parity_test.exs`: read the fenced command blocks of `lagrange-reviewer/references/landing.md`, substitute the fixture's paths, run them in order, and assert the merge commit, the archive, the verdict record entry and the review note; verify S3; oracle: dropping the archive step from a copy of the reference fails S3 on the archive path.
- [ ] 3.2 Write `coding-loop/FR-145/S4` in `ops/test/orchestrator_skill_live_test.exs` with a fixture product whose `Mix.Tasks.Lagrange.Loop` is a stub that records its arguments; verify three of three runs; oracle: a copy of the orchestrator skill without the edit of task 4.1 starts a lane in at least one run.

## 4. The orchestrator skill points at the two skills

- [ ] 4.1 Edit `lagrange-orchestrator` once `ship-the-orchestrator-skill`'s lane has landed: in `SKILL.md` "Mode", lane mode applies only while `Mix.Tasks.Lagrange.Loop` does not load in the product, and otherwise the orchestrator runs `mix lagrange.loop` locally; in `references/lanes.md` "Start lanes" step 3, replace the brief's rule list with the thin prompt fields of `run-the-loop-the-same-on-every-host` design D4 and the line naming `lagrange-lane-protocol`, and name lane branches `loop/CHANGE/lane-N`; replace "Review a hand-back" with a pointer to `lagrange-reviewer` and its route table; replace the merge step with `lagrange-reviewer`'s `references/landing.md`; in `references/tools.md` add `mix gatehouse.openspec.task_commit` and `mix gatehouse.handback`; verify `coding-loop/FR-120` to `FR-127`'s tests and `verification/FR-1060/S3` pass; oracle: a copy of the skill whose `lanes.md` keeps the old merge step lands `coding-loop/FR-127/S2`'s lane with no archive commit, which S2's text as SCR-001 proposes it fails.
  Done in the skill: `SKILL.md` "Mode" (lane mode only while no server is connected and `Mix.Tasks.Lagrange.Loop` does not load, otherwise `mix lagrange.loop` locally), `references/lanes.md` (thin prompt fields of D4, "Follow `lagrange-lane-protocol`.", branches `loop/CHANGE/lane-N`, review through `lagrange-reviewer`, landing through `lagrange-reviewer/references/landing.md`), `references/tools.md` (`mix gatehouse.openspec.task_commit`; `mix gatehouse.handback` was listed). `coding-loop/FR-120` and `FR-121` tests pass (`test/claude_plugin_test.exs`, `ops/test/orchestrator_skill_names_test.exs`).
  Deferred: the box stays open until `verification/FR-1060/S3` (task 5.1) and `coding-loop/FR-127/S2` (`ship-the-orchestrator-skill` task 3.6, under SCR-001's text) exist to run the verify step and the oracle.
- [x] 4.2 Add `evals/evals.json` to `lagrange-orchestrator` with at least three prompts (a park on a spent bound, an open product choice, a `critical` change waiting for `accept`); verify `verification/FR-1061/S1` passes for it; oracle: the plugin test fails naming `lagrange-orchestrator` before the file exists.
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin_test.exs` 23 of 23; `lagrange-orchestrator/evals/evals.json` holds three prompts (a park on a spent bound, an open product choice, a `critical` change waiting for `accept`), each with expectations.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/evals -- moved out of the skill
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_test.exs:199 -- "the shipped lagrange skills pass"

## 5. Names and evals

- [ ] 5.1 Write `verification/FR-1060/S1` and `S2` first in `ops/test/skill_names_test.exs`, then run the extraction of `coding-loop/FR-121`'s check over every `lagrange-*` skill and add skill names and `references/` files; verify S1 to S3; oracle: checking only `SKILL.md` and not `references/` passes S2 when its fixture puts the typo in a reference, so S2's fixture does that.
- [x] 5.2 Write `verification/FR-1061/S1` and `S2` in `test/claude_plugin_test.exs`; verify both, and that the shipped skills pass; oracle: counting prompts across all skills instead of per skill passes a skill with one prompt.
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin_test.exs`; S1 at :168, S2 at :177, the three shipped skills at :199.
  Fault-injection: packages/gatehouse_openspec/test/claude_plugin_test.exs -- skill_eval_failures/2 compares the prompt count summed over every `lagrange-*` skill with three
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_test.exs:190 -- "a skill with two prompts fails even when another has many"
- [ ] 5.3 Write `verification/FR-1061/S3` in `ops/test/skill_evals_live_test.exs` under `:integration_cli`: the runner, the grader session, the two-of-three rule and the `_build/skill_evals/` output; verify S3, and that each shipped skill's eval set passes; oracle: a grader that returns every expectation as held passes S3's stripped copy, so S3 fails that grader.

## 6. Change request and gates

- [ ] 6.1 Put SCR-001 of `ship-the-orchestrator-skill` (lane mode writes the loop's records and retires when the loop loads) to the owner and apply the decision as that SCR says; verify `coding-loop/FR-127/S1` and `S2` pass under the decided text; oracle: a lane-mode merge without the archive commit passes the old `S2` and fails `coding-loop/FR-145/S3`.
  Done: SCR-001 decided 2026-11-05 on the owner's words "Local loop must work the same as the remote one" and applied to `ship-the-orchestrator-skill/specs/coding-loop/spec.md` (FR-127's first sentence, its landing sentence, S2's THEN). Deferred: the verify step waits on `ship-the-orchestrator-skill` task 3.6 and this change's task 3.1.
- [ ] 6.2 Run `openspec validate give-each-loop-role-a-versioned-skill --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`; verify each passes or reports only findings that fail on the base alone; oracle: a scenario id of this change missing from `proposed/contract.yaml` fails `mix openspec.check`.
