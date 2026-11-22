## REMOVED Requirements

### Requirement: `coding-loop/FR-654` - setup proposes a product's slot preparation from its signs

**Reason**: the shape rule it printed now runs by default in every checkout (`testing/FR-1461`), so a printed proposal asks the person to commit a line the default already applies.

**Migration**: `testing/FR-1461` (`Gatehouse.Prepare.signs/1` applies the shape rule when no `prepare:` is declared); `loop: [prepare:]` (`coding-loop/FR-645`) stays the way to declare another list.
