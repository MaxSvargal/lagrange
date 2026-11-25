## Context

A product gates a lane's tree with `mix precommit`; the loop repeats the gate on
the same tree after a red. The pass store keeps a recorded pass per file under
a key of the file's closure, so a rerun on the same tree can skip the files
that passed. On main only the mode with no diff reads the store
(`packages/gatehouse/lib/gatehouse/tests/affected.ex:263-282`); `--since-base`
returns the diff selection from the fork as it is
(`packages/gatehouse/lib/gatehouse/tests/affected.ex:287-299`). The approved
`testing/FR-1504` adds `--unpassed` to the diff modes; the approved
`testing/FR-1505` and `deployment/FR-568` give the seats of one host one store.
This change adds the product setting, the empty-selection verdict and the
loop's use of the store in its route.

## Evidence

MEASURED 2026-11-24, read only, on 130.17.17.61 (dev2):

- `~/orch/prepush-train7-1124.log`: the `affected` step of a Lagrange prepush
  of the tree `dc462d2e12fc...` planned `64 items, 9664 s predicted` at line
  247. It failed at load 198.97 after 1096.1 s (line 1066) and ran again at
  load 46.83 for 571 s (line 1076). The rerun's plan, at line 1195, was `57
  items, 7037 s predicted`: 89% of the items and 73% of the work, while line
  1065 names the failing tests of a few lanes. The selection is by the diff,
  which does not subtract passes (`packages/gatehouse/lib/gatehouse/tests/affected.ex:287-299`).
- Gate logs of this account, `~/orch/*prepush*.log` and `*gate*.log`: 16
  distinct trees named on their first lines (`runs tree <sha>`), of which 2
  were run twice. A small sample; RESHER's own count is much larger and is
  stated in its design.
- Stated by RESHER and not re-measured here: 38 reruns of 27 trees in five days
  cost 42.2 h of ExUnit, median 3915 s, with a median of 3 failed tests before
  the rerun (resher@bdf343114e:openspec/changes/220-rerun-only-unpassed-test-files-on-the-same-tree/design.md,
  the Measurements table). The loop host's seats `~/lane-gate/resher*` each have their own
  clone (the same file, D4).
- Code read: `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:38-50`
  takes a seat's duration for the gate kind from its history, and
  `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:267` is keyed by kind and
  root; neither holds a tree.

## Goals / Non-Goals

Goals: a rerun of a red tree gates only the unpassed files whichever alias the
product uses; a green rerun says so; the loop sends a rerun where it will
finish first given what each seat has already passed.

Non-goals: the ones in proposal.md.

## Decisions

### D1. The setting is one row, the flag stays the switch

`tests: [unpassed: true]` in `.gatehouse.exs` (validated by the settings
schema, `packages/gatehouse/lib/gatehouse/tests/settings.ex`) makes
`choose/3` filter `--since` and `--since-base` as `--unpassed` does.
`--no-unpassed` overrides it for one run, for a person who wants the full diff
selection. Default false, so `testing/FR-1504`'s "without the flag every
selection stays as it is" holds. Rejected: making it the default; a product
opts in, as FR-1504 states.

### D2. An empty selection is green, and says why

Selecting 0 of N files is a legal result when the flag reduced it. The step
exits 0 with the line, runs no lanes and records no pass (nothing ran). A
selection that is empty because the diff reaches no test, with no flag, keeps
today's line. The two are told apart by the count the flag dropped, which
`testing/FR-1504` already prints. Risk: a pass recorded by a run that was
later invalidated by an input outside the closure. The key holds the
environment fingerprint
(`tie-a-recorded-test-pass-to-the-lane-environment`) and `mix prepush` still
runs the whole suite before a merge.

### D3. The seat reports what is left of each red tree

The seat's gate end already records the failed and the not-reached files in
the store. At the end of a red gate the seat writes `remaining` for the tree:
the sum of the recorded durations of the files with no pass, from
`mix gatehouse.affected --unpassed --seconds` (a new switch that prints the
sum and nothing else). `Gatehouse.HeavyRun.Seat.report/2` carries the map of
the last 20 red trees. It is a figure from the seat's own durations; a file
with no duration counts the median of the store. Rejected: probing a seat
before sending the bundle; the tree is not on the seat until the bundle
arrives, and a probe costs a round trip per route.

### D4. The route reads `remaining` by tree

`Lagrange.Loop.Gate.Route.choose/3` takes the tree of the run. For each seat
whose report holds `remaining[tree]`, the run's duration there is that figure
plus the seat's median overhead (the kind's duration less the median of its
test seconds); other seats keep the kind's duration. `Gatehouse.HeavyRun.Route.decide/4`
is unchanged: it already picks the lowest expected finish. The route line gains
`rerun of TREE: seat A est S s, seat B est T s`. Rejected: a seat pin; the
approved FR-1505 non-goal says a pin fights the finish-time choice.

## Risks / Trade-offs

- A `remaining` that is stale after the seat's store is pruned. Prune
  (`mix gatehouse.affected --prune`) drops the trees it clears, and a tree
  with no recorded durations is omitted.
- A seat that reports `remaining` and then is busy: the finish-time rule still
  prefers an idle seat if it finishes first.

## Forward review

### Related changes
- Approved `select-diff-tests-that-have-no-recorded-pass`
  (`testing/FR-1504`): extended; this change never repeats its flag.
- Approved `share-the-test-pass-store-across-a-hosts-seats`
  (`testing/FR-1505`) and `answer-a-seat-report-without-compiling`
  (`deployment/FR-567`, `FR-568`): the store and the report this change reads.
- Approved `route-heavy-gates-by-their-duration-at-the-seats-load`
  (`testing/FR-1347`): the finish-time rule D4 feeds.
- RESHER `220-rerun-only-unpassed-test-files-on-the-same-tree`: tasks 3.1 and
  4.1 wait on this change's pin.
- No open draft or lane (`origin/draft/*`, `origin/land/*`, `origin/lane/*`,
  read 2026-11-24) carries a change on `--unpassed`, `remaining` or a tree
  in the gate route that main lacks.

### Options
Setting plus route estimate (chosen); a flag only (what FR-1504 gives, kept);
a seat pin by tree (rejected, see D4).

### Load and time budget
`remaining` is computed once per red gate end from files already on disk. The
route reads it from the report it already fetches.

### Complexity
One setting, one switch, one report field, one argument.
