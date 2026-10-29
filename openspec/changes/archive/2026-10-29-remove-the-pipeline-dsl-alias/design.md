## Decisions

- **Delete only after the products move.** The removal lands on the pin
  after the one whose bump moved axonn's callers.

## Reuse record

- `gatehouse.api` `### Breaking`: reused for the removal.

## Enforcement

`git grep "use Lagrange.Engine.Pipeline.Dsl" -- packages` names only the
CHANGELOG; `gatehouse.api` refuses the removal without the `### Breaking`
line.
