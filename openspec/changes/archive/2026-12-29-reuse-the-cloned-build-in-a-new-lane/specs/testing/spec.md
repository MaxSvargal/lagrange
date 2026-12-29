## ADDED Requirements

### Requirement: `testing/FR-9176` - a new lane reuses the cloned build

When `mix gatehouse.lane.new` clones a checkout's `_build/` into a lane
(`testing/FR-1109`), each cloned Elixir compile manifest SHALL name the
lane's directories wherever it names the checkout's, or the directory the
checkout's own project or a dependency under its `deps/` was compiled in,
with the manifest's modification time kept. A source that read a
compile-time config value naming such a directory SHALL be compiled again in
the lane, and when the lane's config files and `mix.lock` equal the
checkout's, the manifest SHALL record them as not changed, so that the
lane's first `mix compile` compiles only what differs from the checkout and
what read its directory.

#### Scenario: the lane compiles only what differs and what read the directory {#testing/FR-9176/S1}
- **GIVEN** a checkout built in test whose compile-time config names its directory and holds a regex
- **WHEN** a lane is made from it, or from a copy of it, and `mix compile` runs there after one source changed
- **THEN** only the changed source's module and the module that read the directory are compiled again, and that module returns the lane's directory
