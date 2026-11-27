## Context

The graph check (`packages/gatehouse_openspec/lib/gatehouse/open_spec/graph_check.ex:1`)
lists findings of kinds `overlap`, `stale_delta`, `dangling`,
`dependency`, `guard`, `generic` and `product` (its moduledoc, lines 5
to 12). Contradiction pairs are judged by a model in `verification/FR-1344`
(task 2 of `check-a-draft-against-the-spec-graph-before-approval`, not
ticked). Neither reads a contract test's source.

## Evidence

From `~/lanes/mergewave4-1126.md` (lane mergewave4-1126, 2026-11-26,
130.17.17.61, dev1), the findings it left for a person:

- F1: `coding-loop/FR-611` claims built twice; two `Lagrange.Loop.Claims`
  with two ref layouts on one claims remote (syncfix: `time, head, base`;
  mergewave3: `head, base` then lock lines).
- F2: `coding-loop/FR-438/S1` (main spec) runs `pause --by orchestrator
  --reason "deploy window"` and expects the hold; `coding-loop/FR-444`
  (`hold-work-only-for-its-own-cause-and-say-so`, approved) refuses an
  orchestrator hold without `--for`, `--until` or `--until-load`, exit 2
  (its S3). `switches_test` FR-438/S1 is red on the wave.
- F3: `coding-loop/FR-385/S2` keeps a change failed by three red verdicts
  waiting; `coding-loop/FR-665` (`free-the-loop-from-idle-waits`, on main)
  retries a failed change once when main moves or after
  `failed_retry_hours`. `watch_harness_fault_test` FR-385/S2 stays red.
- F5: `claim_lapse_hours: 6` (`coding-loop/FR-344`, read by Claims) and
  `claim_lapse: 21600` (`coding-loop/FR-611`, `FR-613`, read by Pushed and
  status). Both kept on the wave.

From the brief of this lane: RESHER change 15 decision D11 adds
`release-smoke.sh` calls while the archived change 173's contract test
pins that script's exact call list (its S5). The RESHER train rstrain21
of the same day reds on that archived contract test
(line 262 of `staging_release_test.exs` in the contract directory of the
archived RESHER change `2026-11-21-173-run-release-on-staging-host`, in
`/home/dev2/orch/prepush-rstrain21-1126.log`).

F2 is the `contradicts_flag` shape (same command, same flag set, success
against exit 2); F5 the `setting_alias` shape; D11 the `pinned` shape.
F3 and F1 are not mechanical and stay with `verification/FR-1344` and
the claims.

## Decisions

### D1 Pinned paths are string literals that resolve to tracked files

`GraphCheck.Pinned` reads each test file an approved or archived change's
`contract.yaml` lists, and each file under a change's `contract/`
directory, takes every string literal that equals a tracked path (`git
ls-files` at the base), and builds a map path to tests. A draft's paths
are the backticked paths of its `tasks.md`, of its proposal's
`## Impact`, and the `test:` paths of its proposed contract. A hit is a
blocking `pinned` finding unless the draft's specs hold a MODIFIED
requirement of the pinning change or the draft has an `scr/` file naming
it. Alternative: hash the pinned file and flag any change. Rejected: the
check must speak at draft time, before any edit.

### D2 A flag contradiction is the same argv with opposite outcomes

`GraphCheck.Flags` parses each scenario's WHEN and THEN lines for a
backticked `mix TASK ...` call, normalises its flags to a sorted set of
names (values dropped), and classes the THEN as `ok` (exit 0, prints,
records) or `refused` (exits non-zero, refuses, exit N). A draft scenario
and an approved one with the same task and flag set and different classes
give `contradicts_flag`, naming both ids. The same reader lists settings
keys in backticks followed by a colon; a draft key equal to another key
after dropping `_s`, `_ms`, `_minutes` or `_hours` gives `setting_alias`.
A call it cannot parse gives nothing (the model check of
`verification/FR-1344` still sees it).

## Risks / Trade-offs

- False positives on scenarios that mean the same call under different
  state (GIVEN): the finding is cleared by naming the other change, which
  is cheap and useful to a reviewer.
- Reading every archived contract test costs a scan of a few hundred
  files at the base; it is cached by the base commit like the other
  graph inputs.
