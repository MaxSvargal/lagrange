## ADDED Requirements

### Requirement: `testing/FR-1394` - the template build fetches its directory's deps first

The build that `LagrangeTestKit.Database.mix_build/3` returns SHALL run
`mix deps.get` in its directory, with the build's environment, before
it runs the build's `mix` arguments, under the template's build lock. When
`mix deps.get` fails, the build SHALL raise naming that command and its
exit status, not the template build.

#### Scenario: a directory with a stale package still builds {#testing/FR-1394/S1}
- **GIVEN** a build directory whose `mix.lock` locks a package at a version its `deps/` does not hold
- **WHEN** the template build runs
- **THEN** it runs `mix deps.get` there first, then the build arguments, and returns `:ok`

#### Scenario: a failed fetch names itself {#testing/FR-1394/S2}
- **GIVEN** a build directory whose `mix deps.get` exits 1
- **WHEN** the template build runs
- **THEN** it raises naming `mix deps.get` and exit status 1, and does not run the build arguments
