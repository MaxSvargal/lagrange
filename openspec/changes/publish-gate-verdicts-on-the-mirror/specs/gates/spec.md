## ADDED Requirements

### Requirement: `gates/FR-092` - gate hosts publish each verdict row to the mirror

On a host whose settings mark it a gate host, each row the gate run
records in the verdict store (`Gatehouse.Verdicts.record/2`) SHALL also
be published by `mix gatehouse.verdicts.publish`: the
row SHALL be appended as a git note on the judged tree object under
`refs/notes/gatehouse-verdicts`, and that ref SHALL be pushed to the
checkout's mirror remote with a lease on the commit it fetched. A lost
race SHALL be fetched, merged with the `cat_sort_uniq` strategy and
pushed again, at most 5 times; after that the task SHALL record
`verdict_publish_failed` and exit 75, keeping the local row. A `prepush`
row SHALL name the head it proved. The mirror's `pre-receive` SHALL
refuse an update of `refs/notes/gatehouse-verdicts` from an account the
fleet does not list as a gate writer, naming the list.

#### Scenario: a gate host's row reaches the mirror {#gates/FR-092/S1}
- **GIVEN** a fixture gate host checkout and a bare mirror, and a green `precommit` row for tree T
- **WHEN** `mix gatehouse.verdicts.publish` runs
- **THEN** `git notes --ref gatehouse-verdicts show T` on the mirror prints that row

#### Scenario: two writers both land {#gates/FR-092/S2}
- **GIVEN** two gate host checkouts that publish rows for trees T and U against the same fetched notes commit
- **WHEN** both publish, the second after the first pushed
- **THEN** the mirror's notes hold both rows and the second task retried once

#### Scenario: a non-gate account cannot write verdicts {#gates/FR-092/S3}
- **GIVEN** the rendered mirror `pre-receive` and a push of `refs/notes/gatehouse-verdicts` by an account outside the gate writers
- **WHEN** the push runs
- **THEN** it is refused, the output names the gate writer accounts, and the ref is unchanged

### Requirement: `gates/FR-093` - every reader reads the published rows

`Gatehouse.Verdicts.fetch/3` SHALL return the local row of a tree and gate
when there is one; otherwise it SHALL fetch `refs/notes/gatehouse-verdicts`
from the checkout's mirror remote, within 10 s, and return the last
published row of that tree and gate, marked `source: published`; a row
that carries a settings fingerprint other than the reader's SHALL be
skipped. `mix gatehouse.lane.push` and `mix
gatehouse.passed RUNG COMMIT` SHALL read through it. A failed fetch SHALL
return the local result and print `published verdicts not read: REASON`.

#### Scenario: a lane pushes on a gate host's green {#gates/FR-093/S1}
- **GIVEN** a lane checkout with no local row for HEAD's tree, and a mirror whose notes hold a green `precommit` row for that tree with the reader's fingerprint
- **WHEN** `mix gatehouse.lane.push` runs
- **THEN** it pushes the lane and prints that the verdict is published by the gate host

#### Scenario: a row under another fingerprint is not trusted {#gates/FR-093/S2}
- **GIVEN** a published green row for tree T whose settings fingerprint differs from the reader's
- **WHEN** `Gatehouse.Verdicts.fetch/3` reads T
- **THEN** it returns nil

#### Scenario: an unreachable mirror falls back and says so {#gates/FR-093/S3}
- **GIVEN** a lane checkout whose mirror remote refuses the connection and no local row
- **WHEN** `mix gatehouse.lane.push` runs
- **THEN** it refuses with the "no precommit verdict" text and prints `published verdicts not read:` with the reason
