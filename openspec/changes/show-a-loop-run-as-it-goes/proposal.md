## Why

`mix lagrange.loop run CHANGE` printed nothing for 47 minutes, so a person
could not tell a working loop from a hung one. Its commits read
"converge-a-loop-host-in-one-command 3.6: Prove the test kit under rootless,
after 3.5. As each account star...": the task text cut mid-word, the first
sentence lost in the noise.

## What Changes

- **A run prints a line per phase (`coding-loop/FR-236`).** `Runner.run/3`
  takes a `progress:` function; the runner calls it with the line of each
  event it records (`Lagrange.Loop.Progress.line/2`): task started, coder
  session started, turn ended with tokens, check passed or failed with its
  findings, task ticked, parked or overflowed, loop ended with its exit code.
  `mix lagrange.loop run` passes `Mix.shell().info/1`. With no function the
  runner prints nothing.
- **A task commit's subject is short (`coding-loop/FR-237`).** `CHANGE TASK:
  TEXT`, TEXT being the task's first sentence cut at a word boundary to 50
  characters. The `Change:` and `Task:` trailers stay and carry the task id.

## Non-Goals

- Streaming the coder's own output.
- A quiet flag: the lines go to stdout, a caller redirects them.

## Risks and decided questions

- Risk: `FR-145` in the open change `give-each-loop-role-a-versioned-skill`
  words the subject as the first line cut to 72. Decided: FR-237 supersedes
  that cut; the function is the one shape, so the lane and the loop agree.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-236` and `coding-loop/FR-237`.

## Impact

- `packages/lagrange_loop`: `Runner` (`progress:` option, `record/5`),
  `Progress`, `Mix.Tasks.Lagrange.Loop`.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.TaskCommit.message/3`.
