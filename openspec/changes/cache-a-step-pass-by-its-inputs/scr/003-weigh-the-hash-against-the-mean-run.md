# SCR-003: task 3.1 weighs a key's hash against the step's mean run, not its median

Status: accepted

Recommended: accept; replace the last sentence of task 3.1 and the second risk of design.md as below.

## Trigger

Signature: rule contradicts its own rationale on measured data
Criterion: task 3.1 ("Remove the key from any step whose hash takes more than half its median run"), design "Risks / Trade-offs"
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

Task 3.1, last sentence: "Remove the key from any step whose hash takes
more than half its median run."

Design, Risks: "a step whose hash takes longer than half its median run is
left without a key (`inputs: fn -> nil end`)."

## Why the loop cannot satisfy it

The rule exists so that no key costs more than it saves. A key hit saves
the step's run, so the saving per hit is the mean run, not the median.
MEASURED 2026-11-16 on the Mac seat, `.git/gatehouse/ledger.tsv`, prepush
`ok` and `warned` rows since 2026-11-01: five keyed steps run in two modes,
a fraction of a second most of the time and 10 to 60 s otherwise.

| Step | Runs | Median | Mean | Hash alone, warm |
|---|---|---|---|---|
| `tree_guards` | 35 | 0.3 s | 11.1 s | 0.58 s |
| `complexity` | 142 | 0.5 s | 1.6 s | 0.26 s |
| `deprecations` | 122 | 0.1 s | 3.9 s | 0.28 s |
| `rule_tests` | 138 | 0.2 s | 3.5 s | 0.15 s |
| `signal_listeners` | 51 | 0.4 s | 4.7 s | 0.21 s |

Remeasured 2026-11-17 under the source build of task 1.3 (task 3.1's
record): hash alone 0.44, 0.52, 0.30, 0.27 and 0.36 s in the order above,
each still over half the median and under half the mean.

The median rule removes all five keys, and each removal costs more than it
saves: `tree_guards` would give up 11.1 s per hit on average to save 0.58 s
of hashing. `inputs: fn -> nil end` also turns off the `verification/FR-069`
ledger for the step, so a rerun after a red would run it again too.

## Fault layer

Tasks

## Proposed replacement

Task 3.1, last sentence: "Remove the key from any step whose hash takes
more than half its mean run."

Design, Risks: "a step whose hash takes longer than half its mean run is
left without a key (`inputs: fn -> nil end`)."

## Behavior change?

**NO**

No code reads the rule; it decides which steps keep a key at task 3.1. With
the mean, all 18 keyed steps keep theirs.

## Blast radius

contained
Capabilities affected: none

## Downstream regeneration required

- [ ] contract.yaml (none)
- [ ] specs/testing/spec.md (none)
- [x] tasks.md task 3.1, last sentence
- [x] design.md, Risks / Trade-offs, second item

## Alternatives considered

- Apply the median rule and drop the five keys: rejected, it adds wall time
  on the runs where these steps are slow, which is where a key pays.
- Compare the hash to a high percentile: rejected, the mean is the expected
  saving and needs no chosen cutoff.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: Accepted as proposed. A key hit saves the mean run, so the mean is the bar a hash must clear.
