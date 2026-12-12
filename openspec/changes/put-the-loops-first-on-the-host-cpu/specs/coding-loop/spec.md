## ADDED Requirements

### Requirement: `coding-loop/FR-2358` - the watch builds its checkout with its own mix

The watch's build of its checkout (`coding-loop/FR-1962`) and the compile of its code follow (`coding-loop/FR-966`)
SHALL run the `mix` of the `bin` directory of the Elixir that runs the watch (`coding-loop/FR-2228`), never a `mix`
found on `PATH`, where a loop host's `lagrange-mix` comes first. With no `mix` and `elixir` in that directory, the
build SHALL fail naming it, as a build that did not finish.

#### Scenario: the wrapper on PATH does not build the watch's checkout {#coding-loop/FR-2358/S1}
- **GIVEN** a toolchain whose `bin` holds `mix` and `elixir`, and a `PATH` whose first `mix` is a wrapper
- **WHEN** the watch builds its checkout at boot, and when it follows a landing of loop code
- **THEN** each compile runs the toolchain's `mix compile` in the checkout, and the wrapper runs nothing
