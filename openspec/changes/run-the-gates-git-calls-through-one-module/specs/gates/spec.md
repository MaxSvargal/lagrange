## ADDED Requirements

### Requirement: `gates/FR-077` - the gate packages run git through one module

The `gatehouse` and `gatehouse_openspec` packages SHALL start every `git` process through `Gatehouse.Git`, which SHALL take the executable from its `git:` option, else the `:git` override, else the cached `PATH` lookup of `Gatehouse.Executable`. The `git_through_one_module` source rule SHALL report a file of those packages' `lib` that starts `git` itself, unless the `git_through_one_module` row of the seams file lists it.

#### Scenario: a failed command keeps its status and output {#gates/FR-077/S1}
- **GIVEN** a repository and `Gatehouse.Git.run(dir, ["rev-parse", "no-such-ref"])`
- **WHEN** it runs
- **THEN** it returns `{:error, %{status: 128, output: output}}` with git's message in `output`, and `cmd/3` with the same arguments returns the same output and status as `System.cmd("git", ...)`

#### Scenario: the executable override {#gates/FR-077/S2}
- **GIVEN** a script named by the `git:` option that prints its arguments
- **WHEN** `Gatehouse.Git.cmd(dir, ["status"], git: script)` runs
- **THEN** the script runs with `status`, and without the option the path `Gatehouse.Executable.command("git")` gives runs

#### Scenario: an inline call is reported {#gates/FR-077/S3}
- **GIVEN** a file under `packages/gatehouse/lib` calling `System.cmd("git", ["status"])` and not listed in the seams row
- **WHEN** the source rules run
- **THEN** `git_through_one_module` names the file and line and says to call `Gatehouse.Git` or list the file, and listing the file clears it
