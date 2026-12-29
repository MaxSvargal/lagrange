# SCR-001: a pair threshold of 6.0 reports 79,259 pairs on the real backlog

Status: accepted

Recommended: raise the default pair threshold from 6.0 to 30.0

## Trigger

Signature: contradiction
Criterion: verification/FR-9125
Iterations affected: 1
Cost to date on this criterion: not measured

## Current text

> or when `Related` scores one change's proposal against the other above `pair_threshold` (default 6.0, read from the repository's openspec settings).

## Why the loop cannot satisfy it

6.0 is the score at which two texts share a few common words. On the 742 open
changes of this repository it reports 79,259 pairs, a list nobody can read, so
the report cannot name duplicates. Pairs above each threshold:

| above | 6 | 10 | 15 | 20 | 25 | 30 | 35 |
|---|---|---|---|---|---|---|---|
| pairs | 79,259 | 15,548 | 1,845 | 243 | 56 | 23 | 3 |

The pairs above 30 are the ones a reader finds to overlap. The names' shared
prefix adds 42 more.

## Fault layer

Plan. The number is in design D2 only; the requirement says "the pair
threshold".

## Proposed replacement

> `pair_threshold` (default 30.0, read from the repository's openspec settings)

## Behavior change?

**NO**

The command is new in this change, and its requirement and scenario hold with
either number.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [x] design.md D2

## Alternatives considered

Scores relative to the text's own length: rejected, a second scoring beside
`Related` for one report.

## Decision

By: orchestrator, standing permission item 1
Date: 2026-12-30
Rationale: the number is a default a repository can set, and the requirement text does not change.
