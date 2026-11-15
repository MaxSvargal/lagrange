## Context

The loop host proves each landed `main` with a whole `mix prepush`
(`deployment/FR-258`, `FR-262`) and moves `refs/heads/green` on a pass;
the loops, the stable tags and the deploys take `green` only. The test
step already runs only the tests whose closure has no recorded pass, with
the pass stores shared across seats (`testing/FR-003`, `deployment/FR-263`).
The static steps do not: every proof reads the whole tree.

`precommit` already scopes the same steps by its diff. Gatehouse's planner
marks a step whose `paths:` no changed path reaches `:unaffected`, and
`Ops.DiffScope` narrows the content-read steps (format, boundary per
package, ash codegen, shellcheck, doc links, the test-file checks) to the
changed files (`verification/FR-069`, `FR-1172`). That machinery takes the
changed paths as `changed:`; only `precommit` ever filled it.

### Recorded walls before the change

MEASURED 2026-11-10 from the local timing record (`.git/gatehouse/events.jsonl`,
`prepush` `gate_run` and `gate_step` events since 2026-11-08, every account
on this machine, read with `jq`):

- passing whole `prepush` runs longer than 60 s: 14 runs, 346 / 1466 /
  2121 s (min / median / max); failing runs: 15, 436 / 1156 / 4448 s;
- per passing step, median (max): `affected` 1218 (1515), `boundary.packages`
  214 (968), `sobelow` 194 (747), `package_repeat` 82 (165),
  `packages_compile_alone` 44 (466), `canary` 40 (600), `openspec.check` 26
  (100); every other step 0 to 20 s at the median.

### Measured: a since proof on a real main range

MEASURED 2026-11-10 on this Mac (14 cores), range R4 `1446912e4..ed590f41a`
(one lane landing, 9 paths: three OpenSpec files, `ops/lib/canary.ex` and its
test, and four `lagrange_host` files).

| run | exit | wall | load at end (1, 5, 15 min) |
|---|---|---|---|
| `mix prepush --since G'` | 1 | 4228 s, of which about 10 min queued behind another heavy run | 3.4, 13.4, 33.8; 90 to 146 while it ran |
| `mix prepush` (whole) | - | not completed: queued behind two other lanes' heavy runs for over an hour, then stopped | - |

The since run printed `since <G'>: 9 changed paths scope the steps`. It
failed on findings of the merged scratch tree (`source_rules`, `task_ledger`,
`openspec.check`, one `affected` lane), which a whole run of the same tree
would report too. Per step:

- not run, `unaffected by the diff` (13 steps): `doc_links`, `replay_keys`,
  `loop.rehearsal`, `shellcheck`, `deprecations`, `signal_listeners`,
  `pubsub_check`, `described_actions`, `gettext`, `migrations.check`,
  `check_comments`, `image_packages`, `ash_codegen`. Their recorded medians
  add up to about 144 s of step time; most are `:reads` steps run side by
  side, so the wall they save is smaller.
- narrowed: `boundary.packages` to `lagrange_host` (2229 s at load 100 and
  over; its recorded whole median is 214 s, so the load, not the scope,
  dominates this figure).
- run whole as before, because no `paths:` or `Ops.DiffScope` rule scopes
  them: `packages compile alone` (1517 s), `sobelow` over all 25 projects
  (2217 s), `canary` (657 s), `tree_guards` (261 s), `package_surface` (219
  s), `ansible_lint` (107 s); and `affected` (1432 s), which selects by
  recorded passes in both modes.

What this says. On a small range the since proof removes the cheap steps
and narrows boundary; the wall is still set by `affected`, `sobelow` and
`packages compile alone`, which this change does not scope. Under the load
of the measurement no wall figure is comparable with the recorded medians.
The step accounting is the reliable part: the saving is at most the 13
skipped steps plus boundary's narrowing, about 144 s of step time and
0 to 750 s of boundary at the recorded figures. `sobelow` and
`packages compile alone` are the next levers; `testing/FR-1125`
(`cut-the-prepush-wall-time` D6) skips both on a passed input hash.

Method. A scratch clone of the repository shares the lane's `deps/` and
`_build/` (copy on write) and one snapshot of the common directory's test
pass stores (`lagrange-test-*`), restored before every run, so both runs of
a range start from the same recorded passes. For a range G..T the clone
checks out G, applies this change's `gatehouse` diff as one commit G',
merges G' into T, checks that the diff G'..merge names exactly the paths
of G..T, compiles the test build once, then times `mix prepush --since G'`
and `mix prepush`, each from the restored store, and writes range, mode,
exit code, seconds and load average. The machine's heavy-run queue
(`testing/FR-935`) holds each run behind any other `prepush` on the Mac;
other lanes ran theirs throughout.

Other ranges of the last two days of `main`:

| range | paths | note |
|---|---|---|
| R3 `6dac2afbe..b99f697ed` | 42 | not timed: the queue left no time for it |
| R1 `82555fd4c..ce0290772` | 106 | not timed: a dry run of its test selection picks 328 of 1394 test files in 50 s |
| R2 `ec7f244a2..ed590f41a` | - | touches `ops/lib/lanes.ex`, a test global: the since proof runs whole and costs what today's does |

## Goals / Non-Goals

Goals: a landed `main` costs what its diff since `green` reaches; the whole
proof still runs each night, after a red whole proof, without `green`, and
whenever the diff touches a global; `green` keeps its meaning for the loops.

Non-Goals: the test step's selection (unchanged), a keyless run of every
test (`gates/FR-010` of `block-the-next-landing-on-a-red-full-run`), a
local pre-push proof (unchanged, whole), rewinding `green`.

## Decisions

### D1. `--since REF` fills the `changed:` the planner already reads (`verification/FR-1180`)

`Gatehouse.Gates` resolves REF to a commit, checks it is an
ancestor of HEAD, and returns `Gatehouse.Base.changes/2` from that sha:
committed and uncommitted paths. `run_steps/3` passes them as `changed:` for
any gate but `precommit` (whose own diff wins), and `run_with_ledger/3`
forwards `changed:` and `planner:`. Nothing new decides what a path
reaches: the steps' `paths:` and `Ops.DiffScope` do, as at commit.

Whole, with the reason printed, when REF does not resolve, is no ancestor
of HEAD, the diff cannot be read, or a changed path is `.gatehouse.exs` or a
test global (`tests: globals`, `Gatehouse.Tests.Settings.global?/2`):
those reach every step and every test.

REF is resolved to a sha before the diff because `Base.changes/2` on a
branch name forks from that branch's upstream: a `green` branch tracking
`main` would diff to nothing. A test pins it.

A scoped run records no commit pass in the prepush ledger. A pass there
means "every step passed on this commit", and `passed.import` and the push
hook trust it; a scoped run proves less.

Alternatives: a new gate step or a separate `prepush.since` alias (refused:
gate freeze, and two names for one proof); hashing each static step's
inputs (`cut-the-prepush-wall-time` D6, `testing/FR-1125`, approved, not
built) skips a project whose inputs passed before. The two compose: D6 skips
inside the steps a since run still starts.

### D2. `lagrange-green` picks since or whole; the record of whole verdicts is one file (`deployment/FR-295`)

`lagrange-prepush BRANCH SHA SINCE` passes `--since SINCE` to `mix
prepush` in the unit. `lagrange-green` passes `green` as SINCE when `green`
is an ancestor of the tip, there is no request, and the last whole verdict
in `MIRROR/lagrange-green-full` is not `failed`. Every whole proof writes
`SHA\tpassed` or `SHA\tfailed LOG` there; a since proof writes nothing
there. A red proof of either kind writes `lagrange-green-failed` as today,
so `mix lagrange.loop status` shows `Red main:` unchanged.

### D3. The nightly whole proof is a request file, not a second runner

`lagrange-green-full.timer` (per prepush account, `Persistent=true`,
`lagrange_loop_green_full_schedule`, default 03:00) starts a oneshot that
writes `MIRROR/lagrange-green-full-request`. The green path unit watches it
beside `lagrange-green-request`, and the green service's loop starts
`lagrange-green` once more when the file exists. `lagrange-green` consumes
it and proves the tip whole even when `green` already covers it, unless the
tip already has a whole verdict or the marker names it. One proof runs at a
time as today: the request waits behind a running proof and uses its
seat, and a red nightly proof is handled by the same code as a red push.

## Why the guarantees hold for the loops

`green` means "every gate step passed on a whole proof of some ancestor,
and every step a diff since that proof could reach passed on this commit".

1. Induction. A proof moves `green` only on a pass. A whole proof is the
   base case. A since proof starts from `green`, itself proved, and runs
   every step whose `paths:` or `Ops.DiffScope` rule one changed path
   reaches; the scope is the one `precommit` uses on every commit, so the
   rules are exercised many times a day.
2. A rule that misses a path (a step that reads a file its `paths:` do not
   name) is the only way a since proof can pass where a whole proof fails.
   It is bounded by: the nightly whole proof of the tip, which marks main
   red within a day; the whole fallback on any global or `.gatehouse.exs`
   change; and after a red whole proof, every proof stays whole until one
   passes, so a miss found at night cannot be hidden by the next since
   proof.
3. The test step is unchanged in a since run: it selects by recorded
   passes, exactly as a whole prepush does. The keyless backstop for the
   test store is `gates/FR-010`'s full run.
4. A since proof records no commit pass, so no other host or hook mistakes
   it for a whole one.
5. A red whole proof marks main red exactly as a red per-push proof does
   today: the same marker, the same status line.

## Reuse record

| Existing | Use |
|---|---|
| `Gatehouse.Planner`, steps' `paths:`, `Ops.DiffScope` | Reused as the scope; nothing added. |
| `Gatehouse.Base.changes/2` | Reused for the paths; the ref is resolved to a sha first. |
| `Gatehouse.Tests.Settings.global?/2` | Reused for the whole fallback. |
| `lagrange-green`, its marker, the green path and service | Extended with SINCE, the full record and the request. |
| systemd timers in other roles (`drift`, `backups`) | Same unit shape. |
| `gates/FR-005`, `FR-010` (`block-the-next-landing-on-a-red-full-run`) | Different job (keyless tests); unchanged. |
| `testing/FR-1125` (`cut-the-prepush-wall-time` D6) | Composes; not built here. |

## Enforcement

`gates_since_test.exs` and `gatehouse_run_test.exs` for the scope and the
fallbacks; `loop_host_green_since_test.exs` runs the role's real
`lagrange-green` against a bare mirror; `loop_host_prepush_test.exs`
renders the units, converges the role and runs the rendered `ExecStart`
lines.

## Risks / Trade-offs

- `green` is not rewound after a red nightly proof; the marker and the
  status line tell the loops and the person, as for any red proof today.
- A since run that falls back to whole inside `mix` (a global changed)
  does not write `lagrange-green-full`; the next nightly proof writes it.
- The nightly whole proof costs one whole `prepush` a day on the loop host,
  off the push path.
- A refused start while the request is pending consumes the request; the
  next night asks again.

## Open Questions

- The measured saving on a small range is small, because `sobelow`,
  `packages compile alone` and `canary` are not scoped. Options: (a) land
  this change as is and build `testing/FR-1125` next, which skips `sobelow`
  and boundary on a passed input hash (recommended: the two compose, and
  this change is what moves the cheap steps off the per-push proof); (b)
  also give `sobelow` and `packages compile alone` a `changed:` scope by
  project here, which widens this change into `cut-the-prepush-wall-time`
  D6's ground; (c) drop the since scope and keep only the nightly proof.
- The whole run of R4 and both runs of R3 are still to be timed on a quiet
  machine, or on the loop host after this lands.
