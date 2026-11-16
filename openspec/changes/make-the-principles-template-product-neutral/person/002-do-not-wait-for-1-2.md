Recommended: none
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Do not wait for 1.2's last name to block the rest. MEASURED 2026-11-06 on `main` at the merge into `lane/debt-specs`: `mix gatehouse.step prompt_names` finds 8 names, all in shipped skills under `packages/gatehouse_openspec/priv/claude_plugin/skills/`: `mix gatehouse.openspec.task_commit` 3 times (`lagrange-lane-protocol/SKILL.md:41`, `lagrange-lane-protocol/references/handback.md:5`, `lagrange-orchestrator/references/tools.md:80`) and `mix gatehouse.handback` 5 times (`lagrange-orchestrator/references/lanes.md:45` and `tools.md:79`, `lagrange-reviewer/SKILL.md:31`, `references/checks.md:28` and `references/landing.md:45`); `mix lagrange.loop` now loads. A person adds one `prompt_names: [allow:]` entry per pending name to `.gatehouse.exs`, each reason naming the task that ships it (`give-each-loop-role-a-versioned-skill` 2.1, `hand-back-a-lane-after-a-trial-merge` 2.2) and 2026-11-20, and then 1.2's step change lands at once: `prompt_names` blocks. Verify `mix gatehouse.step prompt_names` exits 0 with the two entries and that `ops/test/prompt_names_step_test.exs` asserts a blocking status. Oracle: a ninth name added to a shipped skill, for example `mix gatehouse.openspec.no_such`, fails `mix precommit` with the entries in place.

Task 1.3 of tasks.md.
