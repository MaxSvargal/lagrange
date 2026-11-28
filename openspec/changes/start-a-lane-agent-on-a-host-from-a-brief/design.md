## Context

The orchestrator runs lanes on hosts by `ssh HOST nohup claude -p "$(cat brief)" --model M`. The brief is a file it wrote on the workstation, and the command line carries the whole prompt. The rules a lane must follow are in a skill the host session may not load.

## Evidence

MEASURED 2026-11-24 on 130.17.17.61 as dev2:

- `ls ~/orch/brief-*.txt` finds 69 briefs. `grep -l` counts: `no-verify` 54, `timeout 600000` 53, `one git command` 47, `prepush` 62. The same four rules are retyped in most of them.
- Read the three covering changes in full before drafting (paths in proposal.md): `brief-a-lane-from-one-task` has no host or ssh clause; `give-every-repository-one-gate-ladder-and-lane-worker` renders `readonly:`, `text:`, `commits: [trailers:]` and `lane_worker: [never_open:, notes:]` into an agent file (its design D5) and has no start command; `start-and-hand-back-a-lane-by-command` is local.
- `git grep -n -i -E "nohup claude|claude -p|lane.start"` over `origin/main` `packages/` finds no command that starts a session on a host; the matches under `openspec/changes/` are the runner's own `claude -p` (`keep-loop-agents-silent-until-the-handoff`) and a test that reads lane-start steps.
- The rules exist once: `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:13` (one `-C` per git command), `:20` (never `--no-verify`), `:60` (no `precommit`, `prepush` or `gatehouse.run` in a runner-commit turn), `:105` (a foreground call with an explicit `timeout`), `:113` (never end a turn while a job you started runs) and `:111` (the lane worktree is `mix gatehouse.lane.done`'s to remove).
- The report path is `LaneReport.path/1` (`packages/gatehouse/lib/gatehouse/lane_report.ex:32-37`): `<git-dir>/lagrange/handback.json` of the worktree.

## Goals / Non-Goals

**Goals:** one command to start a lane agent on a host, the same rules every time, a record of where it runs.

**Non-Goals:** admission, product rules, stopping.

## Decisions

### D1. The prompt travels as a file on stdin

`ssh HOST 'mkdir -p DIR && cat > DIR/prompt.md'` receives rules, blank line, brief on standard input. A prompt on the command line is limited by the host's argument size and shows in the process list. The start is a second ssh call: `nohup sh -c 'claude -p "$(cat DIR/prompt.md)" --model M > DIR/log 2>&1; echo $? > DIR/exit' < /dev/null > /dev/null 2>&1 & echo $!`, which returns the process id and lets the connection close. `DIR` is `~/.lagrange/lanes/NAME` on the host. The ssh executable is replaceable by `--ssh` (as `Lagrange.Loop.Gate.check/4` takes `:ssh`, `packages/lagrange_loop/lib/lagrange/loop/gate.ex:75`), so a test runs a recording script.

### D2. The rules file

`docs/agents/lane-rules.md`, one line per rule, each a paraphrase of a line of the skill, in this order: one git command per call with `git -C`; never `--no-verify`; never retry a command with `--detach`; no `mix prepush` or `mix gatehouse.run prepush` by an agent; foreground waits with `timeout` 600000; do not end while a job you started runs; a worktree you made yourself you remove at the end after your push, and a worktree `mix gatehouse.lane.new` made is left for `mix gatehouse.lane.done`. A test reads each rule's marker phrase and asserts the skill's text holds the same marker, so a rule is added to the skill first.

### D3. The record

`lanes.tsv` is tab separated, appended under the repository's common git directory beside `ids.tsv`, one row per start. `--list` reads it and asks each host once for `DIR/exit`, which the start wrapper writes. A host that cannot be reached prints `unreachable` for its rows and the exit status stays 0.

### D4. Refusals before any ssh

A missing or empty brief, a missing or empty rules file, a model name that is empty and a worktree that is not a directory on the host (checked in the first ssh call) refuse the start with the cause; no process starts.

## Risks / Trade-offs

- The rules file can drift from the skill; D2's test fails first.
- The "remove your own worktree" rule and the lane protocol's "never delete your worktree" differ by who made the worktree; D2 states both in one line so a lane reads one rule.
- A host that kills detached children at logout ends the agent. `nohup` plus no controlling input covers the hosts in use; a systemd scope would be a later change.
