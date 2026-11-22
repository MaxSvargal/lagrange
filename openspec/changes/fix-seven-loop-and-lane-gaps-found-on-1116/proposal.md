## Why

Seven small gaps were found on 2026-11-16 while running the loop and its
lanes. Each was searched for in the living specs and the open changes
(grep of its key words on `origin/main` at `ef599b218`). None has an open
draft that owns its area: the four open `draft` changes are about prepush
cancellation, pages, person runbooks and append-only log merges. The
approved changes that touch the neighbouring text are cited per row and
are not edited. Two of the figures sit in tracked files: the page row
`docs/agents/bytes.ceiling:10` (2676 bytes) and the memory baseline
`ops/baselines/memory.tsv:10` (`registries`, 17 MB).

| # | Evidence (MEASURED 2026-11-16) | Already covered by | Gap | Where it lands |
|---|---|---|---|---|
| 1 | `mix lagrange.loop approve` on a loop database without a migration crashed with a Postgrex `undefined_column` stack trace (`items.target`) | `coding-loop/FR-474` (approved `rehearse-a-change-on-the-loop-host`) covers a local `rehearse` only | every other loop command | `coding-loop/FR-512` |
| 2 | `mix lagrange.loop mcp` printed Mix compile lines such as `==> muontrap` to stdout before the first protocol frame; the muontrap rebuild check prints on every start (seen again in the id_next runs of this lane) | `coding-loop/FR-009` (approved `drive-a-loop-from-a-chat-within-limits`) says the server speaks MCP on standard output, nothing about other bytes | stdout carries only frames | `coding-loop/FR-513` |
| 3 | pool user `dev2` left files in `dev1`'s loop worktrees that `dev1` could not delete: 2 worktrees, 35 MB, moved aside as `.removed-*` | `coding-loop/FR-240` (approved `spread-turns-over-one-loops-accounts`) sets umask 0002 and a shared group; `coding-loop/FR-475` ends a pool user's processes | a tool that sets an explicit mode defeats the umask; nothing repairs or removes what is left | `coding-loop/FR-514` |
| 4 | `openspec/specs/coding-loop/spec.md` 164202 bytes and `openspec/specs/verification/spec.md` 180009 bytes, against the 160000 cap (`verification/FR-071`) | `split-the-testing-capability` is done (`gates` exists). Approved `bring-the-other-specs-under-their-bytes-ceilings` splits `verification` (moves 19250 bytes to `spec-process`) and lists `coding-loop` at 103729 bytes | its measure is of 2026-11-14; `verification` would still hold 160759 bytes after that move, and `coding-loop` is not in its table | task 1.1 and 1.2 of this change (no requirement: the rule is `verification/FR-071`) |
| 5 | `docs/agents/measurements.md` is 19870 bytes against its `docs/agents/bytes.ceiling` row of 2676, so `mix docs.rules` fails any diff that touches it and a lane cannot add a MEASURED line | the page's own header says one line per rule and the full record in `docs/measurements/2026.md`; `budget-the-ratchets-with-headroom` (approved) set the row | the page was never cut back to the row, and no command writes the two places | `gates/FR-023` |
| 6 | a local lane and dev1 loop `1d73a37c` both implemented `infer-dependencies-from-contracts`; the lane held no claim | `coding-loop/FR-241` and `FR-391` (claims, named branches); `mix gatehouse.lane.new --change` claims, `start-and-hand-back-a-lane-by-command` says it adds no start of its own | a lane made by `git worktree add` or `lane.new` without `--change` never claims, and nothing later does | `coding-loop/FR-515` |
| 7 | the `registries` gate peaked at 150 MB against a 17 MB baseline (`ops/baselines/memory.tsv`) at Mac load 40, over the bound of `verification/FR-905` (double plus 100 MB, 134 MB), and failed the precommit of an unrelated diff | `verification/FR-905` fixes the bound; `testing/FR-901` reads live free memory | a peak that depends on host load is judged as if it did not | `gates/FR-024` |

### Evidence for `coding-loop/FR-514`, 2026-11-22

MEASURED 2026-11-22 18:55 MSK on `dev1` (130.17.17.61), read only: under
`/home/dev1/loops/_loop/worktrees/*/*/{_build,deps}`, 29 worktrees hold files
not owned by `dev1`, every one owned by `dev2`, the pool user
(`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:13-23`, umask 002 in
`dev1`'s worktree). Examples: `lagrange/327036e3` 11 436 such paths, 4 939 of
them without group write, made 08:37 to 18:22; `lagrange/fc8547d4` 29 567;
`lagrange/1da55353` 784, all group-writable. Group write is not enough:
`_build/test/lib/ecto/ebin` in 327036e3 is `dev2:resher 2775`, yet `dev1`'s
gate failed `could not touch ...: not owner` (EPERM), because Mix's
`File.touch!` in `Mix.Tasks.Compile.App` sets an explicit time, which only
the owner may do. In `1da55353` a `File.cp!` into `deps/phoenix/priv` was
refused. Both failures came from the routed precommit's `mix gatehouse.remote`
compiling here, so the gate ran on the loaded loop host instead of the check
host (`compare-both-seats-load-per-core-before-a-refused-gate-falls-back`).
The group repair of D3 (b) would not have fixed either case.

## What Changes

- **`coding-loop/FR-512`**: every `mix lagrange.loop` command except
  `setup` checks that the loop database holds the migrations the code
  expects, and when it does not, prints `run mix lagrange.loop setup`,
  prints no stack trace and exits non-zero. The MCP tools return the
  same text as an error result.
- **`coding-loop/FR-513`**: the `mcp` server writes only protocol frames
  to standard output. Compile, dependency and rebuild output goes to
  standard error, and a start whose build is current prints nothing at
  all.
- **`coding-loop/FR-514`**: a turn that runs as a pool user leaves its
  files removable by the loop's user, and removing a worktree falls back
  to a removal run as the user who owns what is left. No `.removed-*`
  directory remains.
- **`coding-loop/FR-515`**: `mix gatehouse.openspec.task_commit CHANGE
  TASK` takes the claim of CHANGE for the lane's branch when none is
  held, and refuses naming the holder when another holds it.
- **`gates/FR-023`**: `docs/agents/measurements.md` keeps one line per
  heading within its row, and `mix gatehouse.measured` writes the full
  record to `docs/measurements/<year>.md` and replaces the line.
- **`gates/FR-024`**: a step that fails its memory bound runs once more
  alone, and fails only when the second peak also passes the bound; the
  message names the host load of each sample.
- **Spec sizes**: split `coding-loop`, and a second subject of
  `verification` if the move of `bring-the-other-specs-under-their-bytes-ceilings`
  leaves it over the cap.

No new capability is added by this plan; the split task names the one
the owner picks. The apps touched are `lagrange_loop` (rows 1 to 3),
`gatehouse_openspec` (rows 4 to 6) and `gatehouse` (row 7). The change
adds no resource module.

## Impact

`coding-loop` grows by four requirements while it is over the cap, so
task 1.2 lands with or before the first of them. Rows 5 and 7 add
requirements to `gates`, which is under the cap. Nothing here edits an
approved change or a living spec directly.
