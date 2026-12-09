## Context

See proposal.md, Why. An SCR's acceptance has two halves: its record (status and decision) and the contract rows its new scenarios need. The first is a plain file edit; the second touches `contract.yaml`, which `readonly` protects and only an approval commit opens (`verification/FR-9139`).

## Decisions

- **D1. One commit carries both halves.** The task writes the SCR record and the contract rows and commits them together, so no state exists where an SCR is accepted and its scenario has no row.
- **D2. A new rule, `grant`, not a reuse of `instruction`.** `instruction` refuses covers over `contract.yaml` on purpose (`verification/FR-9137`). A `grant` commit names the grant it acts under and covers exactly the change's `scr/` files and its `contract.yaml`; `Gatehouse.Base` counts it for those paths only.
- **D3. The person runs it, as with `instruct`.** It is refused for an `agent` or `runner` actor and needs git's `user.email` in `persons:`, so the person step stays the person's, made in one command.
- **D4. A scenario's test is found, not passed.** The task looks up each new scenario id in the tree's `@tag scenario:` and `@tag subject:` lines; a scenario with none is refused by name, since a row without a test would fail `test.contracts` later.

## Risks / Trade-offs

- [A grant reference is free text] -> it is recorded and shown, not checked; the person running the command vouches for it, as with `Instruction:`.
- [The test lookup finds the wrong file when two tag the same id] -> refused, naming both.

## Forward review

### Related changes

- `bound-a-persons-instruction-to-what-it-covers` (`verification/FR-9135` to `FR-9140`): extended with a third person rule.
- `queue-every-persons-decision-in-one-place` (`verification/FR-1121`): its SCR status writer is reused.
- `grow-a-contract-by-rule` (`verification/FR-1191`, approved, not built): decides a generic-extension SCR by a standing rule without a person; this change is the person's own acceptance of a contained one, and both share the `## Decision` writer.

### Options

Two-way door: the task and the rule can be removed; commits made under it stay valid history.

### Load and time budget

One `git grep` for tags and one commit per run.

### Complexity

One Mix task, one rule clause in `Gatehouse.Base`.

### Resource bounds

None: bounded by the change's SCR files and scenarios.

### Recursion and re-entry

None. A second run on an accepted SCR finds nothing open and exits 0 without a commit.

### Failure and degraded mode

Any refusal writes nothing and names the SCR or scenario; the hand path stays.

### Security and tenancy

The rule opens `contract.yaml` only for a listed person's commit that names it in `Covers:` and is authored by that person (`verification/FR-9138`); an agent cannot make one.

### Public interface

New task `mix gatehouse.openspec.scr.accept CHANGE --grant REF --reason TEXT`; new trailer values `Approval-Rule: grant` and `Grant:`.

### Observability

The commit's trailers name the grant and the person; each refusal appends a friction row (`verification/FR-1106`).

### Second and third step

Let `--by orchestrator` approval suggest the command when a change holds an open contained SCR.
