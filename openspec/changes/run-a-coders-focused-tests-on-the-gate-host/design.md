## Context

A slot's precommit is routed by `Lagrange.Loop.Gate.Route.choose/2`
(`packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:22`) and a remote
one is sent whole by `Lagrange.Loop.Gate.Bundle.send/3`
(`packages/lagrange_loop/lib/lagrange/loop/gate/bundle.ex:18`). A coder's
focused tests have no route: the lane gate has no entry for them
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:142`)
and the prompt names a bare `mix test`
(`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:45`).

## Evidence

- Owner, 2026-11-28 (translated): "We are bound by 130 at load 100 while
  178 idles: optimise, apply as hotfixes."
- Orchestrator, 2026-11-28: 130 load 70 to 100 on 16 cores; 178 41% idle
  on 64 cores with 27 GB free.
- Orchestrator, 2026-11-28: about 140 `mix test` commands in the slots of
  the 40 newest coder transcripts, all on 130.
- The lane gate's gate list (`lagrange-lane-gate:106`, `:142`) and its
  light gates (`lagrange-lane-gate:306`): precommit and precommit-step only.
- Lanes lggreen-1128 and lgsteward4-1128 found no way to send named test
  files to 178.

## Decisions

### D1 A light gate in the existing entry

`files:` joins `light_gate`, so it takes the precommit's seats, floor,
`--wait`, `--detach`, wall time and verdict lines with no new setting. Its
paths are checked before any seat (relative, `*_test.exs`, under `test/`,
numeric `:LINE`, a character set without globs), so the list is safe to put
in the unit's shell.

### D2 One run per app directory

The repository is an umbrella of packages with their own `mix.exs`. A file
runs in the directory that holds its first `test/`, as the packages' own
`mix test` does, with the tree's `deps/` as `MIX_DEPS_PATH` when the
package has none. Runs follow the files' order; the exit is the last
non-zero one.

### D3 Only failures and one summary line

The coder reads the output in its context. An awk filter keeps ExUnit's
numbered failure blocks, the last 20 lines of a run with no summary (a
compile error) and one `files: T tests, F failures in D directories, exit S`
line; deps output goes to a log printed only when it fails.

### D4 The precommit route, unchanged

`mix lagrange.focus` asks the route for the kind `mix precommit`, so the
same seat history, ceilings and `GATEHOUSE_LOCAL_ONLY` apply. A seat that
prints no seat line (busy, refused), a bundle that fails, or exit 255 after
the seat line runs the files here, as a refused precommit does. The task is
the one command the prompt names, so a coder needs no host or bundle
knowledge.

## Risks / Trade-offs

- A run on 178 compiles the seat's tree: a first run after a deps change
  can take longer than a local run. The route's seat history covers
  precommits, not focused runs; a busy 178 sends the run back to 130.
- A remote run's output streams only when it ends.

## Open Questions

None.
