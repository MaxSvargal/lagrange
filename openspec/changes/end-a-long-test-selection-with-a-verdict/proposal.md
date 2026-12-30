## Why

Metric: the share of a product's selection gates that end without a verdict. Measured on the check host from 24 to 30 December 2026 for the largest product: 44 of 79 gates ended on a machine fault, 14 of them at the 9000 s wall, and 14 of 35 selected 3488 to 4247 of about 4400 test files. Every broad gate printed `0 with a recorded pass`.

Recorded passes exist and are written during the run (`testing/FR-2045`), yet three things keep a gate from using them:

- The pass store of a product that names it under `~/` is one per host. Of 28 consecutive gate pairs of one branch, 14 had no changed global file and still found almost no pass. One commit was gated four times on 29 December and found none each time: the second gate chose its tests while the first had not finished one, and the third and fourth ran on the other host. The keys were not the cause: both seats of the first host computed the same key for all 4247 files.
- A run stopped at its wall loses the times and the whole-file skips of the files it finished, so a host that never ends a broad run never learns how long it takes: one host planned 12 s for a selection that ran 5521 s.
- A test file with `defmodule` in a string can be held back to the end of the suite: up to 74 of 4247 files. The same count took the compiler's own module of a file for one of its test modules, so a file could be recorded before its second module had run (now counted at `packages/gatehouse/lib/gatehouse/tests/recorder.ex:195`).

A selection that cannot end before the wall starts anyway, says nothing, and is stopped hours later.

## What Changes

- The recorder writes a finished file's times and whole-file skip with its pass, and counts the modules a file defines from its syntax tree and only its own loaded ones (`testing/FR-2045`).
- A merged pass keeps the time its store recorded it, so two hosts may read each other's store and each still ages out (`testing/FR-2079`).
- A selection planned longer than the time left says so before its first lane, and is cut into parts that each fit: one here, one on each other host's seat with room (`testing/FR-12281`).
- `GATEHOUSE_PARTS=1` in a host's gate row lets such parts leave a run that is otherwise kept on its host (`testing/FR-1437`). Without it the line is printed and nothing leaves.

## Non-Goals

- Which tests a change selects. The closure reaches almost every file of the measured product and moves most keys; `select-tests-by-the-functions-they-reach` owns that.
- Sharing recorded times between hosts: each host learns its own.

## Capabilities

- `testing`: FR-2045, FR-2079 and FR-1437 are modified, FR-12281 is added.

## Impact

- `gatehouse`: the recorder, the pass store, the lanes of the selection, a new internal module for the parts, and the choice of a seat on another host. No other package changes.

## Consumers

- Every product gated by `gatehouse`. Cost: none, the behaviour across hosts is off by default. Escape hatch: leave `GATEHOUSE_PARTS` and `GATEHOUSE_SHARED_PASSES` unset.
