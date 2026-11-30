## Context

A loop coder turn is `claude -p` in a slot worktree with the tools
`Read,Edit,Write,Bash,Grep,Glob,Skill,TaskStop`, the coder system prompt,
the product's skill and the turn-waits hook. Every build, test, format,
loop and host command it needs goes through Bash in the slot. The scan in
Evidence shows where its tokens go.

## Goals / Non-Goals

Goals: fewer tokens per task with no loss of first-pass rate; one tool
surface the platform owns; a coder cannot run what belongs to the platform.
Non-goals: the reviewer and planner (almost no sessions), new models or
routing.

## Decisions

### D1. Cap reads in the hook, not in the agent CLI

`BASH_MAX_OUTPUT_LENGTH` would cut every Bash output, test summaries
included, in the middle and silently. The hook rewrites only commands made
of reads, keeps the head of the output (the part a coder reads), adds one
line that says how much was cut and how to read a range, and keeps the exit
status through `PIPESTATUS`. A command with a here-document, a redirect to
a file, a command substitution or any non-read word is left alone. Caps:
150 lines for a file read, 60 for a search or listing, the points the scan
measured. The rewrite runs inside the turn-waits hook, after its refusals,
so `turn_waits: :allow` leaves both out (`coding-loop/FR-481/S5` holds).

### D2. The skill once per session

`Prompt.next/1` renders the fields with `skill: nil`. The session already
holds the skill's body from its first prompt; the fields still name the
change and the task, as `coding-loop/FR-002` asks. A planner keeps the
invocation: its later prompt (a replan) invokes a different skill
(`coding-loop/FR-017/S4`).

### D3. Platform-only commands as turn-waits rules

Four rows in `turn-waits.rules` (`loop-tool`, `converge`, `ssh`,
`deps-get`) with the same prefix rule as the `gate` row, so a word inside
quotes or arguments passes. `ssh` is refused outright: a coder's remote
work is `mix lagrange.focus` today and `lagrange check` later.

### D4. The tool surface (draft)

| Need during a turn | Today | Cost per task (measured) | Target |
| --- | --- | --- | --- |
| Task text, spec lines, files and tests it touches, prior failure | `cat tasks.md`, `sed -n` over proposal, design and specs | 253k (9.5%) | `lagrange task` prefetched into the first prompt |
| Find code | `grep -rn`, `git grep`, `sed -n` around hits | 244k (9.1%) | `lagrange search` (code index), Grep tool |
| Read a file | `sed -n`, `cat`, `head` through Bash | 713k (26.7%) | Read with offset and limit; reads capped (`FR-1933`) |
| Edit | `sed -i`, `perl -0pi`, `python3 -` (503 calls) beside Edit and Write (236) | 164k (6.1%) | Edit and Write only |
| Format | `mix format` in the slot (185 calls) | 27k | `lagrange format` after the turn |
| Compile, affected tests, credo | `mix gatehouse.affected --since`, `mix compile`, `mix test` in the slot | 26k plus gate output 150k | `lagrange check` after the turn, failures only |
| Focused test while working | `mix lagrange.focus`, `mix test` | in the above | `lagrange check PATH` |
| Spec check and ids | `mix gatehouse.openspec.check`, `id_next` | small | `lagrange spec` |
| Know-how | `openspec-apply-change` body, lane protocol, skill listing | 420k (15.7%) | one short loop skill, listing of the role's skill only |
| Loop state, converge, remote host, deps | `mix lagrange.loop` (20), converge, ssh, `deps.get` (39) | 12k plus risk | none: refused (`FR-1935`) |
| Wait on a job | `TaskStop` (100), Monitor, until-loops | 6k | none: foreground or the runner's gate |

What the coder loses: `mix lagrange.loop` (any verb), `mix host.converge`
and playbooks, `ssh`/`scp`/`rsync`, `mix deps.get`/`update`/`unlock`,
background jobs and waits, and in the full surface any `mix` in the slot.
The platform enforces it in the coder's tool policy: the turn-waits rules
refuse each with the surface command that replaces it, and the `--tools`
list stays the role's.

### Enforcement

`read_cap_hook_test.exs`, `platform_only_rules_test.exs` and
`batch_skill_once_test.exs` run each built scenario.

## Reuse record

- `turn-waits.sh` and its rules file: the refusal rows and the hook chain.
- `RolePrompt.fixed/1`: the later prompt's fields.
- The check-host entry of `build-and-test-only-on-the-check-host`, the task
  pack and the code index: the draft surface calls them, never copies them.

## Evidence

Scan of 2026-11-29 over every transcript of the last 7 days under the dev1
loop slot and worktree project dirs (`*loop-slots*`, `*loop-worktrees*`,
both account homes): 386 sessions; 89 rehearsal sessions (change
`rehearsal`) and 2 reviewer sessions left out; 295 coder sessions over 199
distinct change and task pairs (Lagrange 206 sessions, 136 tasks, 3.07M per
task; RESHER 89 sessions, 63 tasks, 1.82M per task). Tokens are the sum of
input, cache-creation and cache-read tokens over each session's API calls
(531.8M); a content item is charged its size in tokens times the number of
calls after it, at the session's measured characters per token (2.42 on
average). The loop's own figure of about 1.0M per closed task counts
differently; the shares below apply to either.

Tokens by phase (share of input, per task):

| Phase | Share | Per task |
| --- | --- | --- |
| Reads before the first edit (ramp-up) | 31.4% | 840k |
| System prompt and tool schemas | 11.5% | 308k |
| Skill bodies (`openspec-apply-change`, lane protocol) | 10.0% | 267k |
| Tool output read back after the first edit | 9.4% | 251k |
| Reads after a red gate (repair) | 9.0% | 241k |
| Tool call inputs | 6.4% | 170k |
| Edits | 6.1% | 164k |
| Skill listing | 5.5% | 147k |
| Prompts | 3.7% | 98k |
| Gate output during repair | 3.2% | 86k |
| Gate output | 2.4% | 64k |
| Assistant text | 1.0% | 27k |

Top repeated or needless calls (share of input, per task, count):

| Finding | Share | Per task | Count |
| --- | --- | --- | --- |
| File reads through Bash (`sed -n`, `cat`, `head`, `tail`) | 26.7% | 713k | 1673 |
| Change documents read through Bash | 9.5% | 253k | 541 |
| Searches through Bash (`grep`, `git grep`, `rg`) | 9.1% | 244k | 1018 |
| `openspec-apply-change` body | 8.5% | 227k | 339 |
| Bash reads past 150 lines (the excess) | 7.1% | 191k | 463 |
| Same file read again by Bash, no edit between | 4.7% | 125k | 264 |
| `ls`, `wc`, `find` listings | 3.5% | 94k | 345 |
| Whole-file `cat` over 300 lines (excess) | 3.2% | 87k | 123 |
| Skill loaded again by a later batch task | 2.9% | 77k | 42 sessions |
| Search output past 60 lines (excess) | 2.3% | 63k | 215 |
| Lane protocol loaded in a slot | 1.7% | 46k | 100 |
| `mix format` by hand | 1.0% | 27k | 260 |
| `mix gatehouse.affected --since` by hand | 1.0% | 26k | 242 |
| `python3` in Bash (edits bypassing Edit) | 1.0% | 25k | 275 |
| Converge, ssh, `deps.get` | 0.4% | 9k | 39 |
| Gate run again with no edit between | 0.2% | 7k | 39 |

Full Read calls over 300 lines (5) and test output over 200 lines (1) are
rare: coders already pipe test output through `tail`. No Bash read command
was repeated verbatim, so a repeat refusal saves nothing.

No-edit sessions: 152 of 295 (52%). 89 ended on their first call with "Not
logged in" or the 5-hour limit (1.9M tokens). The 63 others (16.5M tokens,
261k each), classified from their closing notes: an `{after:}` task not
built 26, work outside this repository 7, the orchestrator's answer said
stop or the task was already done 7, a dependency ticked without code 4,
the slot on another change's branch 4, a gate load wait or timeout 4, a
verify-only task with nothing to edit 4, a precondition after landing 2, a
person-commit task 2, a hook refusal 1, a missing dependency or machine 2.
41 of the 63 (an unbuilt or codeless dependency, a slot on another
branch, a task already done or stopped) and all 89 sign-in or limit ends
are decidable before the turn (`coding-loop/FR-1938`).

Steps deterministic enough for the platform, share of 203 sessions with 3
or more calls: reading the change documents 91% (88% in the first five
calls), git inspection 85%, `mix format` 50%, `mix test` 42%,
`gatehouse.affected` 34%, `TaskStop` 31%, precommit or a step 27%, compile
21%.

## Risks / Trade-offs

- [A coder needs more than 150 lines] -> the cut line names how to read a
  range; a Read call with offset and limit is not capped.
- [A rewritten command loses a `cd`] -> the read runs in a pipeline
  subshell, so a `cd` inside it does not carry to the next call; coders
  already run each call from the worktree root.
- [`ssh` refused for a legitimate need] -> the closing note's
  `missing_machine` reaches a person.

## Migration Plan

None. Removing the `exec` line of `turn-waits.sh` restores uncapped reads.

## Open Questions

None. Decided 2026-11-29 by the orchestrator under the owner's standing grant to apply its own
recommendations: `coding-loop/FR-1939` replaces the default skill `coding-loop/FR-002` names with the
short loop skill.
