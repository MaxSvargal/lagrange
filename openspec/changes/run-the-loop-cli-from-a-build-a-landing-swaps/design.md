## Context

Evidence is in proposal.md. `coding-loop/FR-509` states the outcome (no compile, no lock) but a command started through
Mix in a checkout a landing just changed compiles before the task runs. The fix moves the CLI off Mix's project load,
onto a build that only a landing replaces.

## Forward review

### Related changes

- Builds on `end-and-repair-parked-runs` (`coding-loop/FR-509`) and reuses the kept-by-tree build idea of the
  `lagrange-mix` shim. Leaves `serve-the-loop-to-the-orchestrator-from-its-host` (MCP over the watch socket) and
  `deliver-every-landed-fix-to-its-hosts` (`coding-loop/FR-1916`, the run units) as they are.

### Options

Two-way door: `mix lagrange.loop` keeps working, so dropping the entry returns to today.

- A: installed build per tree, `current` link, a Mix-free entry (chosen).
- B: a Mix release of the loop per landing: a second packaging of the same code, slower to make, and the release
  would need its own config path.
- C: route every CLI call over the watch's socket: answers only the commands the watch serves, and none while the
  watch is down.

### Load and time budget

One compile per landing per loop checkout, under the host's heavy-run admission; each CLI call saves that compile.
A call costs a VM start, about 1 to 3 s.

### Complexity

O(1) per call; O(builds) per prune.

### Resource bounds

At most two builds per checkout plus the ones a running VM holds; each is the size of one `_build`.

### Recursion and re-entry

A second landing during an install starts one more install after it; the link only ever moves to a finished build.

### Failure and degraded mode

A failed install leaves `current` where it was and records the failure in the verdict stream; calls go on answering
from the previous build. No build at all: exit 69 with the command that makes one, never a compile.

### Security and tenancy

The build directory belongs to the loop's account and is read only by it; no new credential.

### Public interface

`lagrange-loop ARGS` entry; `mix lagrange.loop install-build`.

### Observability

The entry prints the build's tree on `--version`; the install writes a verdict-stream row per landing.

### Second and third step

Start the watch's and runner's units from the same `current` build, retiring the per-unit compile.
