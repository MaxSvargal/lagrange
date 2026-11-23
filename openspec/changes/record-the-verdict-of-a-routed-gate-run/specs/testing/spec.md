## ADDED Requirements

### Requirement: `testing/FR-1487` - a green gate routed to a seat records its tree's verdict

When the heavy queue's routed run (`Gatehouse.HeavyRun.Remote.run/2`) or an attached `mix gatehouse.remote` run of a whole gate, `precommit` or `prepush`, exits 0 on a seat that reports the tree this end sent, it SHALL record a `Gatehouse.Verdicts` row on that tree with status `ok` and the seat's name, and a green prepush of a clean HEAD SHALL also record the HEAD's pass. A run that exits non-zero, a run whose host reports another tree, and a `step:NAME` run SHALL record no verdict.

#### Scenario: a green routed gate records its tree's verdict {#testing/FR-1487/S1}
- **GIVEN** a clean HEAD and a seat that reports the HEAD's tree and exits 0
- **WHEN** the heavy queue runs `prepush` on it, or `precommit` is started attached
- **THEN** the tree has an `ok` verdict for that gate naming the seat, and the prepush also records the HEAD's pass

#### Scenario: a red, moved or step run records none {#testing/FR-1487/S2}
- **GIVEN** a seat that exits 1, a seat that reports another tree, and a `step:sobelow` run that exits 0
- **WHEN** each runs from the heavy queue
- **THEN** the tree has no verdict and the HEAD no prepush pass
