## ADDED Requirements

### Requirement: `coding-loop/FR-485` - a green proof over an older base lands by an incremental re-proof

When `mix lagrange.land` holds a green prepush verdict for each of its heads and the base of at least one is not the mirror's current `main` M, it SHALL merge M and the heads in its throwaway worktree in queue order, and SHALL prove that merge with one re-proof: a prepush run through the heavy-run queue, marked `reproof`, without `--all`, whose steps and tests are skipped on the keys the heads' runs recorded (`testing/FR-1186`, `testing/FR-003`, `testing/FR-1125`), so that only a step or test whose input key the merge changed runs. It SHALL NOT start a whole prepush of any head again. A green re-proof SHALL land by the compare-and-swap of `coding-loop/FR-359`. A head whose merge conflicts SHALL leave the candidate before any run, the command SHALL name it with the conflicted paths, and, when the head is a loop run's branch, that run SHALL get the base-conflict ask of `coding-loop/FR-253`; the other heads go on. A red re-proof of more than one head SHALL be bisected as `testing/FR-1221` says. When `main` moves again before the push, the command SHALL merge it and re-prove once more, up to three re-proofs in one landing, narrowing the one retry of `coding-loop/FR-359/S2`; after the third it SHALL stop naming both heads and push nothing. Each re-proof SHALL print, and record in the landing's verdict row, its wall seconds and the counts of steps and tests it ran and skipped.

#### Scenario: only the steps the delta touched run {#coding-loop/FR-485/S1}
- **GIVEN** a head H with a green verdict on base B and its keys recorded, and `main` moved past B by one commit that changes only `docs/guide.md`
- **WHEN** `mix lagrange.land H --batch b1 --push` runs
- **THEN** one re-proof runs, only steps whose `paths:` match `docs/guide.md` run, every test is reported as passed earlier, no whole prepush starts, and `main` and `green` hold the merge

#### Scenario: a conflict asks the lane and starts no run {#coding-loop/FR-485/S2}
- **GIVEN** a green head H of a loop run, and `main` moved by a commit that changes the same line of `lib/a.ex` as H
- **WHEN** `mix lagrange.land H --batch b1 --push` runs
- **THEN** no run is queued, `main` is unchanged, the output names H and `lib/a.ex`, and the loop run is `waiting` with the base-conflict ask naming `lib/a.ex`

#### Scenario: green heads land as one candidate {#coding-loop/FR-485/S3}
- **GIVEN** green heads H1 and H2 on older bases that merge cleanly with each other and with `main`
- **WHEN** `mix lagrange.land H1 H2 --batch b1 --push` runs
- **THEN** one merge holds `main`, H1 and H2, one re-proof runs, and `main` moves once

#### Scenario: main keeps moving {#coding-loop/FR-485/S4}
- **GIVEN** a green re-proof whose compare-and-swap finds `main` moved, three times in a row
- **WHEN** the command runs
- **THEN** it merges and re-proves after the first and second moves, stops after the third naming both heads, and no remote ref moved

#### Scenario: the re-proof reports its cost {#coding-loop/FR-485/S5}
- **GIVEN** the landing of S1
- **WHEN** the re-proof ends
- **THEN** the output and the landing's verdict row hold its wall seconds and the counts of steps and tests it ran and skipped
