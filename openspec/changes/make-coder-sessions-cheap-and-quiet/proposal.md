## Why

The owner, 2026-11-28 (translated): "Analyse how the loop agents work, fix every error, give the agents tools to work more efficiently, apply it as a hotfix."

Evidence (orchestrator, 2026-11-28, from the 40 newest coder transcripts under `/home/dev1/.claude/projects/-home-dev1-loops--loop-slots-*`, measured with `~/lanes/.ctx.py` and `~/lanes/.bash.py`):

- The session base is small: the first context holds 20k to 26k tokens. The cost is length: heavy sessions run 185 to 207 messages with context peaks of 137k to 177k, so each round re-sends the whole context (17M to 22M context tokens per session, about 90% cache reads).
- Bash dominates: `sed -n` 190 calls (395k chars of output), `grep -n` 150 (167k), `python3 -` 144, `git -C` 92 (100k), `sed -i` 77, `git grep` 58, wait loops 54, `mix test` about 140 runs, `mix format` 39 (87k chars), `cat tasks.md` (97k chars, the whole file read again), `ls -lt` (75k), and 52 reads of the agent's own background output or transcript files under `~/.claude/projects` and `/tmp/claude-1000` (polling background jobs).
- RESHER change 193 burned 16M tokens for 7 of 18 tasks: turns with `before_first_edit` of 1.8M to 2.4M and `edited=false` (journal rows 15989 and 21027 of `mix lagrange.loop log da8e0e04` in `~/loops/resher`). The figure sums cache reads at full weight, while a cache read costs a tenth of an input token. Its tasks carried estimates of 350k and 550k against a soft share of 176k.

The code that keeps it so, read on `lagrange@c03a645e9`:

- `lagrange@c03a645e9:packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:209`: `before_first_edit` sums `context + output`, raw, so a reading turn of cache reads looks ten times dearer than it is, and the per-session ramp in `status` repeats it.
- `lagrange@c03a645e9:packages/lagrange_loop/lib/lagrange/loop/spend.ex:128`: the spend hold sums weighted tokens (`coding-loop/FR-453`) but its reason names one figure, so a reader cannot match it to the raw sums of the journal.
- `lagrange@c03a645e9:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2391`: a turn counts its spend and its context only; nothing ends a turn that reads round after round without an edit until its context reaches the soft share (`lagrange@c03a645e9:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2411`).
- `lagrange@c03a645e9:packages/lagrange_loop/lib/lagrange/loop/prompt.ex:43`: the coder prompt's `long_jobs` section names no tool that reads one task or prints only problems, so agents `cat` whole files and poll output files.
- `lagrange@c03a645e9:packages/lagrange_loop/lib/lagrange/loop/runner.ex:1617`: a task starts whatever its estimate; a split happens only after a session failed (`lagrange@c03a645e9:packages/lagrange_loop/lib/lagrange/loop/runner.ex:3317`).

Open drafts and approved changes checked first: `route-each-task-to-the-cheapest-model-that-passes` picks the model, not the session length; `coding-loop/FR-453` (weights) and `coding-loop/FR-282` (change spend) are kept and reused here. None caps reading rounds, gives the slot quiet tools or sizes a task before it starts.

## What Changes

- **`coding-loop/FR-1649`: ramp-up and spend count price.** `before_first_edit` of a turn and the per-session ramp in `status` weigh each token class by its price weight (input 1, cache creation 1.25, cache read 0.1, output 5, the `budget: [weights:]` of `coding-loop/FR-453`); the raw sum is kept beside it as `before_first_edit_raw`. A spend hold names the weighted sum and the raw sum. `change_spend:` and `session_spend:` already count weighted tokens, so their limits keep their meaning unchanged.
- **`coding-loop/FR-1650`: a round cap per coder turn.** A coder turn that passes `idle_rounds:` model rounds without an edit or a commit is told to end with a closing note marked partial, halts 10 rounds later, and the task continues in a fresh session from that note (up to `repairs:` times, then a choice item). The default is derived from the session soft share (`session_tokens * soft_share / 8000`, 22 at the defaults); `false` turns it off.
- **`coding-loop/FR-1651`: quiet tools named in the coder prompt.** `mix gatehouse.openspec.task CHANGE [ID]` prints the current task (id, text, files) instead of `tasks.md`; `mix gatehouse.quiet compile|test|format` prints only errors, warnings and failing tests with their file and line, or the files format changed, plus one summary line; `mix gatehouse.quiet wait FILE` blocks until a background job ends and prints its exit and a bounded tail. The `long_jobs` section of the coder prompt names them.
- **`coding-loop/FR-1652`: plan-time task sizing.** A task whose `{tokens: N}` estimate exceeds the session soft share is split by a planner turn before its first coder turn; a split the plan check refuses is recorded and the task starts whole.

## Non-Goals

- Changing the weights, the session wall or the soft share.
- Rewriting the Bash habits the prompt does not cover (`sed -n` ranges stay the agents' choice).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1649` to `coding-loop/FR-1652`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: every coder turn of every loop (Lagrange and RESHER on the pin).
  Cost: one counter per model call; a turn past the round cap starts a fresh session (base 20k to 26k tokens) instead of re-sending its context.
  Escape hatch: `loop: [idle_rounds: false]` keeps today's turns; a task without an estimate is never presized.
- `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex` and `status.ex`: the journal rows and the `status` ramp figures.
  Cost: one more key per turn row; old rows convert at their turn's weighted-to-raw ratio.
  Escape hatch: `before_first_edit_raw` holds the old figure.
- `packages/gatehouse/lib/mix/tasks/gatehouse.quiet.ex` and `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.task.ex`: new tasks every slot carries through its gatehouse deps.
  Cost: none until called.
  Escape hatch: the plain `mix compile`, `mix test` and `mix format` still work.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Priced share of the raw tokens a coder turn reports | 100% (raw sums) | 21% (measured over the 40 newest sessions: 12.0M priced of 56.9M raw) |
| Reads of `tasks.md`, output files and transcripts per heavy session | 52 polls, `cat tasks.md` 97k chars | 0 |
| Tasks started with an estimate over the soft share | 193: 350k and 550k against 176k | 0 |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/{agent/stream.ex,spend.ex,status.ex,weights.ex,config.ex,runner.ex,prompt.ex,tasks.ex}`, `packages/lagrange_loop/test/fixtures/loop/prompts/coder_system.txt`.
- `packages/gatehouse/lib/gatehouse/quiet.ex`, `packages/gatehouse/lib/mix/tasks/gatehouse.quiet.ex`.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/tasks.ex`, `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.task.ex`.

Port: this change was written and implemented on the RESHER line of Lagrange (commits fcdce3d56b e7d4f8f487 058d87fc34 c701754fba e3ed673df4, hotfix branch `hotfix/hf-approve-agenttools-1129`), which diverged from this main. Here it lands as its own change: cherry-pick those commits where they apply and resolve the rest against this main's code. Where a task names a gate on host 178, run the gates this repository's loop runs instead. Operator 2026-11-29 (translated): "Yes, apply the recommendations."
