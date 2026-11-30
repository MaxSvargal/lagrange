## ADDED Requirements

### Requirement: `verification/FR-9106` - one id a branch added moves everywhere the branch wrote it

`mix gatehouse.openspec.renumber --id OLD [--to NEW]` SHALL replace OLD,
and each scenario id under it, with NEW in every line the branch added
since its merge base with the base branch, in any tracked file except the
`contract.yaml` of an open change past `draft`, and in no other line. It
SHALL take NEW from the branch's id reservation when `--to`
is absent and claim it when given, before writing any file, and SHALL then
rewrite the archive index and the obligation lock from their writers. It
SHALL refuse, writing nothing, when no line the branch added names OLD,
when the base already holds the branch's holder of OLD as an archived
change, a living spec heading or an approved contract, or when NEW is
held.

#### Scenario: an id archived only on the branch moves {#verification/FR-9106/S1}
- **GIVEN** a base whose approved change holds `fixture/FR-200`, and a branch that archived its own change holding `fixture/FR-200`, adding it to the living spec, to an SCR of another change, to a script and to a test tag
- **WHEN** `mix gatehouse.openspec.renumber --id fixture/FR-200` runs on the branch
- **THEN** each of those added lines names the reserved new id and its scenario ids, the base's approved change and every line the base wrote are unchanged, `fixture/FR-2000` is unchanged, the archive index and the obligation lock equal what their writers render, and the task prints `fixture/FR-200 is now` the new id

#### Scenario: a published holder is refused {#verification/FR-9106/S2}
- **GIVEN** a branch whose holder of `fixture/FR-200` is an archived change the base already holds
- **WHEN** the task runs with `--id fixture/FR-200`
- **THEN** it fails naming the archive on the base, and no file changes

#### Scenario: a taken target is refused {#verification/FR-9106/S3}
- **GIVEN** the branch of S1 and `--to fixture/FR-201`, which another change holds
- **WHEN** the task runs
- **THEN** it fails naming the holder of `fixture/FR-201`, and no file changes

### Requirement: `verification/FR-9107` - a renumber fails when a reference is left

After it writes, the id mode of `mix gatehouse.openspec.renumber` SHALL
read every line the branch added once more and exit non-zero naming each
`path:line` that still holds OLD as a whole id, and SHALL exit non-zero
when the id check still finds OLD held by more than one holder.

#### Scenario: a line the task may not edit {#verification/FR-9107/S1}
- **GIVEN** the branch of `verification/FR-9106/S1` that also added a scenario row naming `fixture/FR-200` to the `contract.yaml` of an approved change
- **WHEN** the task runs
- **THEN** it exits non-zero naming that `path:line` and `renumber-approved-ids-through-a-proposed-contract`, the contract is unchanged, and the files it did rewrite stay rewritten for the author to read

#### Scenario: a clean move reports no leftover {#verification/FR-9107/S2}
- **GIVEN** the branch of `verification/FR-9106/S1`
- **WHEN** the task runs
- **THEN** it exits 0 and `mix gatehouse.openspec.ids` finds `fixture/FR-200` held once, by the base's change
