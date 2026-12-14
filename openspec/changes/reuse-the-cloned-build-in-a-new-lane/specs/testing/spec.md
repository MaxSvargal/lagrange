## ADDED Requirements

### Requirement: `testing/FR-9176` - a new lane reuses the cloned build

When `mix gatehouse.lane.new` clones a checkout's `_build/` into a lane
(`testing/FR-1109`), each cloned Elixir compile manifest that names the
checkout's directory, or a directory under it, SHALL name the lane's
directory in its place, with the manifest's modification time kept, so that
the session hook's `gatehouse.githooks` step and the lane's first `mix
compile` compile no module of the product or of its path dependencies that
the checkout had compiled.

#### Scenario: the lane of a built checkout compiles nothing again {#testing/FR-9176/S1}
- **GIVEN** a checkout built in test whose path dependency holds the `gatehouse.githooks` task
- **WHEN** `mix gatehouse.lane.new` makes a lane from it
- **THEN** no `.beam` of the lane's build differs in modification time from the checkout's, and `mix compile` in the lane prints no `Compiling` line
