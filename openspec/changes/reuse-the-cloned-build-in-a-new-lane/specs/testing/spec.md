## ADDED Requirements

### Requirement: `testing/FR-9176` - a new lane reuses the cloned build of its dependencies

When `mix gatehouse.lane.new` clones a checkout's `_build/` into a lane
(`testing/FR-1109`), each cloned Elixir compile manifest of a project under
the checkout's `deps/` SHALL name the same project under the lane's `deps/`,
with the manifest's modification time kept, so that the session hook's
`gatehouse.githooks` step and the lane's first `mix compile` compile no
module of a dependency the checkout had compiled. A manifest of the
checkout's own code SHALL be left as it is, so that code compiles again in
the lane: its modules hold the absolute directory they were compiled in.

#### Scenario: the lane reuses the dependencies' build and compiles its own code {#testing/FR-9176/S1}
- **GIVEN** a checkout built in test whose path dependency under `deps/` holds the `gatehouse.githooks` task
- **WHEN** `mix gatehouse.lane.new` makes a lane from it, and `mix compile` runs in the lane
- **THEN** after the lane is made no `.beam` of the lane's build differs in modification time from the checkout's, and after the compile no `.beam` of the dependency does, while the product's own `.beam` files are compiled again
