## Why

The owner asked on 2026-11-24 for "proposals to automate platform processes, make work with the platform faster and more efficient". The orchestrator starts a lane agent on a host by writing a brief file and then typing `ssh HOST nohup claude -p "$(cat brief)" --model M`, and pastes the same house rules at the top of each brief. Nothing records which lane runs where, or where its log and report are.

MEASURED 2026-11-24 over the 69 brief files `~/orch/brief-*.txt` that one account (dev2) wrote: 54 name `--no-verify`, 53 name `timeout 600000`, 47 name one git command per call and 62 name `prepush`. The rules are retyped in most briefs, and a brief that omits one gets a lane that breaks it.

### Open changes matched (read first, as the owner asked)

- `brief-a-lane-from-one-task` (main, approved, `testing/FR-1287`, `FR-1288`): `mix gatehouse.brief --task CHANGE TASK` prints what one task cites. It shortens the data part of a brief. It starts nothing and carries no rules (`openspec/changes/brief-a-lane-from-one-task/proposal.md:22`).
- `give-every-repository-one-gate-ladder-and-lane-worker` (main, approved, `coding-loop/FR-161` to `FR-163`, 0 of its lane-worker tasks ticked): a generated `.claude/agents/lane-worker.md` carries the product's trailer, read-only paths and never-open paths, and a brief then holds only the task (`openspec/changes/give-every-repository-one-gate-ladder-and-lane-worker/proposal.md:52-63`). It renders product facts from `.gatehouse.exs`. It carries none of the process rules above and starts nothing on a host.
- `start-and-hand-back-a-lane-by-command` (main, approved, `coding-loop/FR-153`, `FR-154`, `FR-257`): `mix gatehouse.lane.new`, `lane.done` and the hand-back report, all on the machine the command runs on. It starts no agent and no host session.

The rules themselves are already written once, in the `lagrange-lane-protocol` skill (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:13`, `:20`, `:60`, `:105`, `:111`, `:113`). A host session that was not told to load it, or has no plugin, never reads them. What no change covers is the start on a host and the record of it. So the gap is narrower than the owner's three: the rules and the task brief are covered or approved; the host start is not.

## What Changes

- **`coding-loop/FR-830`: `mix gatehouse.lane.start NAME --host HOST --brief FILE --model M --worktree DIR` starts a lane agent on a host with the house rules in front of the brief.** The prompt is the text of one repository file, `docs/agents/lane-rules.md` (key `lane_start: [rules:]` of `.gatehouse.exs` overrides the path), then a blank line, then the brief. The prompt is copied to the host over the ssh connection's standard input into a file, never put on a command line, and the agent is started from that file, detached from the connection with no input, its output in a log file. Every rule in the rules file restates a rule of `lagrange-lane-protocol`; a test fails a rule the skill does not hold, so the file is not a second source.
- **`coding-loop/FR-831`: the start is recorded and listed.** One row per start in `<git-common-dir>/gatehouse/lanes.tsv`: lane name, host, model, UTC start time, process id, log path on the host, and the lane's report path on the host (`Gatehouse.LaneReport.path/1` of the worktree there, `packages/gatehouse/lib/gatehouse/lane_report.ex:32-37`). `mix gatehouse.lane.start --list` prints the rows with the host's exit code once its `exit` file exists. A second start of a name whose host directory exists is refused unless `--again` is given.

## Non-Goals

- Choosing the host, the model or the lane count; admission stays with the orchestrator and `admit-coders-and-agents-by-measured-load`.
- Generating product rules: `coding-loop/FR-161`. When it lands, the agent definition carries them and this file keeps the process rules only; the command then needs no change.
- Stopping a lane, reading its report or removing its worktree: `mix gatehouse.lane.done` and `mix gatehouse.lane.report` (`coding-loop/FR-257`, `FR-153`).
- Passing any credential: the host's own session environment signs `claude` in. The command reads no token and puts none in a file or on a command line (`CLAUDE.md`, "Credentials").

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-830` and `coding-loop/FR-831`, the host start and its record.

## Impact

- App: gatehouse_openspec.
- Code: new `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.lane.start.ex` and `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_start.ex`; new `docs/agents/lane-rules.md`.
- Tests: new `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_start_test.exs`.
- Operator: the orchestrator's host start is one command, and the briefs stop carrying the rules.

## Consumers

- The orchestrator, which starts lanes on loop hosts today by hand. Cost: one command per lane. Escape hatch: the hand `ssh ... claude -p` still works.
- A product repository that runs gatehouse: it writes its own `docs/agents/lane-rules.md` or sets `lane_start: [rules:]`. Cost: one file. Escape hatch: without the file the command refuses and names the key.
