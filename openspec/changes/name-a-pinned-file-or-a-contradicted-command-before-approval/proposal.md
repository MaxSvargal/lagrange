## Why

Contradictions between approved changes are found today when a merge wave
or a train runs their tests together, hours after both were approved.
The merge wave `mergewave4-1126` of 2026-11-26 left five such findings
for a person (design.md, Evidence): `coding-loop/FR-438/S1` runs `pause
--by orchestrator` with no condition while the approved `coding-loop/FR-444`
refuses exactly that call (F2); `coding-loop/FR-385/S2` keeps a failed
change waiting while `coding-loop/FR-665` retries it (F3); two settings
`claim_lapse_hours` and `claim_lapse` name one lapse (F5); two lanes built
`coding-loop/FR-611` claims with two ref layouts (F1). In RESHER, change
15's decision D11 adds `release-smoke.sh` calls against the exact call
list that the archived change 173's contract test pins (S5).

The approved change `check-a-draft-against-the-spec-graph-before-approval`
gives one graph check (`verification/FR-1343`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/graph_check.ex:1`)
and a model judgment of contradicting pairs (`verification/FR-1344`). Its
pairs come from shared commands and settings, judged by a model, and none
of its kinds looks at the files a contract test pins. Two of the five
findings above are mechanical: the same command with the same flags and
opposite outcomes, and a draft that edits a file an approved test reads
verbatim. This change adds those two checks, deterministic and blocking,
and asks the draft to name the other side before approval.

The owner approved the proposal on 2026-11-26 (translated: "Yes, apply
them all").

## What Changes

- **A `pinned` finding (`verification/FR-9106`).** The graph check reads
  the tracked paths a contract test of every approved or archived change
  names as string literals (a test listed in its `contract.yaml`
  scenarios, or a file under its `contract/` directory). A draft whose
  `tasks.md`, proposal `## Impact` or proposed contract names such a path
  gets a blocking `pinned` finding naming the path, the test and its
  change, unless the draft names that change with a MODIFIED requirement
  or an `scr/` file on it.
- **A `contradicts_flag` and a `setting_alias` finding
  (`verification/FR-1430`).** A draft scenario and a scenario of another
  approved change that run the same `mix` task with the same flags, one
  ending in a success and the other in a refusal or non-zero exit, give a
  blocking `contradicts_flag` unless the draft names the other with a
  MODIFIED requirement or an SCR. A settings key in a draft that equals an
  existing key up to a unit suffix (`_s`, `_ms`, `_minutes`, `_hours`)
  gives a blocking `setting_alias`.
- Both feed the steward's `approve_clean` rule of `coding-loop/FR-565`
  as blocking findings, with no new rule.

## Non-Goals

- Two lanes building one requirement at the same time (F1): claims of
  `claim-requirement-ids-when-a-change-is-drafted` and the loop claims
  decide that, not the draft check.
- Judging free-text contradictions: `verification/FR-1344` keeps that.
- Editing any approved text: the finding asks the draft to name the other
  change; the person decides through MODIFIED or an SCR.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: ADDED `verification/FR-9106` and `verification/FR-1430`.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.GraphCheck` (two kinds), new
  modules `Gatehouse.OpenSpec.GraphCheck.Pinned` and
  `Gatehouse.OpenSpec.GraphCheck.Flags`, `mix
  gatehouse.openspec.graph_check`.
- Tests: `packages/gatehouse_openspec/test/gatehouse/open_spec/graph_check_pinned_test.exs`
  and `packages/gatehouse_openspec/test/gatehouse/open_spec/graph_check_flags_test.exs`
  (new).

The app touched is `gatehouse_openspec`. No `lagrange_host` role and no
resource module is touched.

## Consumers

- RESHER: reads the graph check at its next gatehouse pin raise; its
  `contract/` tests are read as they are.
- The orchestrator and the steward: a blocked draft names what to write.

Cost: two graph check modules and two finding kinds.
Escape hatch: a finding is cleared by naming the other change in a MODIFIED requirement or an SCR.

## Metric

- `post_approval_contradictions`: findings of a merge wave or a train
  that two approved changes contradict each other. Baseline 5 on
  2026-11-26 (F1, F2, F3, F5 of mergewave4 and RESHER 15 D11). Target: 0
  of the `pinned` and `contradicts_flag` shape for drafts approved after
  task 2.1 lands, falsified by one such finding in a wave report.

## Open Questions

- Should a `pinned` finding block or advise? Options: (a) block until the
  draft names the change; (b) advise. Recommendation: (a); naming costs a
  line and the miss cost a person's decision after a red train.
- Should a test's string literals count when they are glob patterns?
  Options: (a) only exact tracked paths; (b) globs too. Recommendation:
  (a), globs make noise across every file of a directory.
