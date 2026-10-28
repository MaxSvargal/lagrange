## Decisions

- **Ratchet, not block.** Over 1,300 references exist; blocking would stop
  every commit.
- **Upstream specs count.** An id held by an `upstream:` spec tree passes,
  so a product citing the framework's ids is not counted.

## Reuse record

- `ScenarioLinks.ids/2` and its upstream reading; `IdNext`'s heading parse.

## Enforcement

Tests keyed `testing/FR-298/S1`, `S2` over a fixture tree.
