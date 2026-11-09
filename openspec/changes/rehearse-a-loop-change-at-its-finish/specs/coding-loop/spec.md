## ADDED Requirements

### Requirement: `coding-loop/FR-252` - the finish rehearses a loop change itself

When the finish gate of a converged change, or the gate of its
landing, fails with `loop.rehearsal` (`coding-loop/FR-246`) naming only
that change as its one failing step, the finish SHALL rehearse the
change on its worktree as `mix lagrange.loop rehearse` does, SHALL
commit the `rehearsal.txt` it writes on the change's loop branch, and
SHALL run the gate again. A rehearsal that does not converge SHALL
replace the step's finding with one that carries the rehearsal's
outcome. A repair task SHALL NOT carry a `loop.rehearsal` finding for
the change it repairs.

#### Scenario: a converged rehearsal is committed and the change lands {#coding-loop/FR-252/S1}
- **GIVEN** a change whose task edits `packages/lagrange_loop/lib/` and a finish gate that fails `loop.rehearsal` for it until its `rehearsal.txt` exists
- **WHEN** the loop finishes the change and the rehearsal's turn converges
- **THEN** a commit `CHANGE: rehearsal` holding `rehearsal.txt` lands with the change, the reviewer runs, and no repair task opens

#### Scenario: a rehearsal that does not converge goes to a repair with its outcome {#coding-loop/FR-252/S2}
- **GIVEN** the change of S1 whose landing's gate fails `loop.rehearsal` for it
- **WHEN** the finish rehearses it and the rehearsal's turn ends blocked
- **THEN** repair task `finish-1` opens, its prompt holds the rehearsal's outcome and not the `loop.rehearsal` finding, and nothing lands
