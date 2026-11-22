## Context

The fleet file already knows which hosts hold which products and derives
the forwards between them. It does not know where a product's loop runs,
so nothing can tell a person that a mirror is the wrong one. Separately,
the runner already measures whether a turn edited, after the turn ends;
it has a halt hook per model call but no time-based end for a turn that
edits nothing.

## Evidence

- Reported by the orchestrator, 2026-11-22: 13 commits and two approvals
  pushed to `loop@217.194.148.240` were invisible to the loop until pushed
  to `dev1@130.17.17.61`.
- MEASURED 2026-11-23 on `origin/main` (`c75688f9c`): `Fleet.derive/2`
  returns `forwards`, `authorized`, `peers`, `known_hosts` and `seats`
  (`packages/lagrange_host/lib/lagrange_host/fleet.ex:135`), nothing per
  product's loop; the loop host role installs `post-receive` and no
  `pre-receive` (`roles/loop_host/tasks/mirrors.yml:161`, no other hook
  template under `roles/loop_host/templates`); `LanePush` takes the URL of
  remote `server` as it is (`lane_push.ex:104`).
- MEASURED 2026-11-23 on `person/approve-lessons-1122`: `coding-loop/FR-761`
  reads back the pushed ref from the same remote; it passes on any mirror
  that accepted the push.
- Reported in the loop status of 2026-11-21: "91% of gate time not green;
  56% of 39 coder turns made no edit" (the line of
  `packages/lagrange_loop/lib/lagrange/loop/status.ex:109`).
- MEASURED 2026-11-23: the stream reader sets `edited` once the turn ends
  (`agent/stream.ex:122`); `Agent.Cli` halts a turn when `on_call` returns
  `:halt` (`agent/cli.ex:248`), the hook the hard wall uses; there is no
  `no_edit_minutes` or similar key in `Lagrange.Loop.Config`.
- MEASURED 2026-11-23 00:58 MSK on 130.17.17.61: load 77.4 on 16 cores,
  4.8 per core, above the loop's `load_per_core` default of 2.0
  (`packages/lagrange_loop/lib/lagrange/loop/config.ex:109`); a turn's commands time out at such loads.

## Decisions

### D1. `loops:` and the registry (`deployment/FR-557`)

A row's `loops:` lists products whose loop runs on it; a `loop` row
without it runs every product it holds, a `check` row none. Each product
held by any row has exactly one loop row, or the fleet is refused naming
the product and the rows. `derive/2` adds `mirrors`: for each product the
host holds, `:loop` when this row runs its loop, else the loop row's
`<ssh>:/srv/git/<product>.git`. `mix host.fleet mirrors [--json]` prints
one row per product: loop host, mirror URL and the forward chain of
`deployment/FR-478`. The role writes `/etc/lagrange/mirrors`, one line
`PRODUCT loop` or `PRODUCT URL`, which the hook reads, so the hook needs
no fleet file at run time.

The case of 2026-11-22: rows `dev1` (loop, `ssh: dev1@130.17.17.61`,
lagrange, resher) and `loop217` (loop, `ssh: loop@217.194.148.240`,
lagrange) both default to running lagrange's loop, so the fleet is refused
until `loop217` sets `loops: []` or another list. With `loops: []`,
`loop217`'s mirror of lagrange names `dev1@130.17.17.61:/srv/git/lagrange.git`.

### D2. The pre-receive hook (`coding-loop/FR-781`)

A mirror whose line names a URL gets `hooks/pre-receive`. It reads each
pushed ref; a ref under `refs/heads/lane/`, `person/`, `draft/`, `land/`
or `loop/` is refused unless `LAGRANGE_FORWARD=1` is set. The fleet key's
forced command on a loop host (`deployment/FR-478`) becomes `env
LAGRANGE_FORWARD=1 git-shell -c "$SSH_ORIGINAL_COMMAND"`, so forwards
pass. The refusal is one block on stderr, which git prints as `remote:`
lines:

```
lagrange's loop reads dev1@130.17.17.61:/srv/git/lagrange.git, not this mirror; nothing was taken
fix: git remote set-url server dev1@130.17.17.61:/srv/git/lagrange.git
```

`main` and tags are not refused: a host may take a person's push of main
to be forwarded as today. `LanePush.do_push/4` and the person push's step
print the last `remote:` line of a refused push as their last line, after
FR-761's `not pushed:` line. Rejected: a client check of the `server` URL
against a list in each product (a second registry), and refusing in
`post-receive` (the refs are already written).

### D3. Ending an empty turn (`coding-loop/FR-782`)

The runner gives each coder turn of a task run a deadline of
`no_edit_minutes` (loop setting, default 20, `none` turns it off) from the
turn's start. `Agent.Cli.collect/5` gains a timer message; at the deadline,
if the stream holds no edit tool call, it halts the turn as a wall does.
Planner and reviewer turns are not timed. The cause is the first match,
over the turn's tool results, newest first:

| cause | match |
|---|---|
| `load_timeout` | a result with an ExUnit or command timeout while the one-minute load per core was over `load_per_core` |
| `compile_failure` | `== Compilation error`, `could not compile dependency`, `(CompileError)` |
| `not_owner` | `Operation not permitted`, `not owner`, `Permission denied` on a path under the worktree |
| `missing_tool` | `command not found`, `could not find an executable`, `No such file or directory` for the command run |
| `conflict` | `CONFLICT (`, `unmerged files`, a `<<<<<<<` line in a read file |
| `no_progress` | none of the above |

The `turn` event gains `ended_early: true` and `empty_cause`. A turn that
ends by itself with no edit gets `empty_cause` too, with `ended_early:
false`. After an early end the run takes today's path for a turn that
moved no line, unless the cause hands it to a path already specified:
`load_timeout` waits for the load as `coding-loop/FR-756` does, and
`conflict` goes to the resolution of `coding-loop/FR-765` when that is in
effect.

### D4. Daily figures (`coding-loop/FR-783`)

`Status.gate_spend/1` adds `no_edit_causes`, a count per cause, and
`ended_early`. The status line appends the causes in a fixed order,
leaving out zeros: `...; 56% of 39 coder turns made no edit (load_timeout
9, compile_failure 5, not_owner 3, no_progress 5; 14 ended early)`.

## Risks / Trade-offs

- A long read-only investigation is cut at 20 minutes. The halt keeps the
  session, so the next turn continues it; `no_edit_minutes` is per loop.
- A mirror outside the fleet still accepts anything; the fleet's
  `mirrors` command lists the mirrors it covers, so a gap is visible.
