## Why

Every `mix lagrange.loop` call an operator or the orchestrator makes on the check host runs Mix in the loop's shared
checkout: it loads the project, takes the build lock of the checkout's `_build`, and compiles whatever a landing moved.
The approved `coding-loop/FR-509` already says a `mix lagrange.loop` command SHALL NOT compile the project it runs in and
SHALL NOT hold the build lock while its command runs
(`openspec/changes/end-and-repair-parked-runs/specs/coding-loop/spec.md:211`), and `coding-loop/FR-450` lets a declared
read-only gate command build privately when it finds the lock held (`openspec/specs/coding-loop/spec.md:3101`). Neither
holds while the command is started through Mix in a checkout whose tree a landing just changed: Mix compiles before the
task runs, and a private copy of `_build` still compiles. On a loop host the `lagrange-mix` shim already runs
`mix lagrange.loop` on a build a seat compiled and sent back, kept by tree
(`lagrange@f76548c73:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:46` to `:49`), yet on host
178 the calls of the loop's own checkout still waited on the shared lagrange-mix build lock and recompiled (Evidence):
that build is made on demand, by the call, for the tree the call finds.

## Evidence

Reported to this lane for host 178 on 2026-12-06 (the host was not read from this lane):

- Every `mix lagrange.loop` call in `/home/gate/loops/lagrange` waited on the shared lagrange-mix build lock, printing
  "Waiting for lock" or "waiting for the build lock", and recompiled.
- Calls took 76 s and more at load 60 to 100.
- One call crashed with `Lagrange.Loop.Backoff` undefined: the build was mid-recompile while a landing changed the tree.
  The module is defined at `lagrange@f76548c73:packages/lagrange_loop/lib/lagrange/loop/backoff.ex:1` (since
  9683197c7, 2026-11-25) and called at `lagrange@f76548c73:packages/lagrange_loop/lib/lagrange/loop/runner.ex:212`, so
  the call saw a torn build, not a missing module.

Specs and open changes checked first: `coding-loop/FR-509` and `coding-loop/FR-450` above; the approved
`print-no-command-line-in-a-build-lock-wait` (what the wait line prints) and `serve-the-loop-to-the-orchestrator-from-its-host`
(the orchestrator's MCP entry over the watch's socket) remove neither the compile nor the lock of a CLI call; the approved
`deliver-every-landed-fix-to-its-hosts` (`coding-loop/FR-1916`) restarts a run on new code but says nothing of the CLI.
No open draft covers a prebuilt CLI build.

## What Changes

- **The loop CLI runs from an installed build a landing swaps (`coding-loop/FR-2133`).** After each landing the host
  compiles the landed tree of the loop's checkout once, into a directory of its own named by the tree, and then points
  one `current` link at it with an atomic rename. Builds older than the two newest, and not held by a running VM, are
  removed.
- **One entry, no Mix project.** A `lagrange-loop ARGS` entry the `loop_host` role installs runs the loop's command
  line from the `current` build with the checkout as its root: it loads no Mix project, takes no build lock, and
  compiles nothing. A call that starts while the link moves keeps the build it opened. `mix lagrange.loop` keeps working
  as today; the orchestrator's tools and the operator docs name `lagrange-loop`.
- **A missing build is said, not built.** With no `current` build the entry exits 69 naming the build directory and
  the command that makes one; it starts no compile.

## Non-Goals

- The watch's and runner's units: `coding-loop/FR-1916` already restarts a run on the installed build.
- The orchestrator's MCP server: `serve-the-loop-to-the-orchestrator-from-its-host`.
- A Mix release of the loop: the installed build is the compiled `_build` of the landed tree and its deps.
- Loop hosts with the `lagrange-mix` shim: they keep the seat-built VM build of the shim.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2133` (added).

## Metric

- p90 wall seconds of `status`, `inbox` and `log` on the check host, from the entry's own timing line. Baseline 76 s and
  more at load 60 to 100 (2026-12-06, reported). Target: under 5 s at the same load.

## Impact

- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` (the command line callable without Mix), a new installer of
  the build in `packages/lagrange_loop/lib/lagrange/loop/`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/` (the `lagrange-loop` entry, the post-landing build unit beside
  `lagrange-deploy` and `lagrange-canary`).
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/tools.md` (the entry it names).
- Users: the operator and the orchestrator get answers in seconds at any load, and no answer is ever a crash of a
  half-built tree.
