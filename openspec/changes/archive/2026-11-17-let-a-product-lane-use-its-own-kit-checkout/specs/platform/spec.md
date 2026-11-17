## ADDED Requirements

### Requirement: `platform/FR-271` - a product's root pin follows `LAGRANGE_PATH`

A product's root `mix.exs` SHALL declare its Lagrange dependency as
`{:lagrange, lagrange_source(git: URL, ref: REF)}`, beside `lagrange/1`,
where the private function `lagrange_source/1` SHALL return a `path:`
dependency on `LAGRANGE_PATH` when the variable is set and the given
`git:` pin otherwise, each with `manager: :make, app: false, compile:
false`. With `LAGRANGE_PATH` set, `mix deps.get` SHALL leave `mix.lock`
byte for byte unchanged and no Mix command SHALL read `deps/lagrange`.
`lagrange_kernel.upgrade` SHALL rewrite a literal `{:lagrange, git: ...,
ref: ...}` entry of the root `mix.exs` into that form, keeping its URL and
ref, and `Lagrange.Product.Wiring.findings/1` SHALL name a literal entry
by file and line. `mix lagrange.upgrade <ref>` SHALL read and move the
ref inside that form and leave the function unchanged.

#### Scenario: a local kit checkout builds with no lock mismatch {#platform/FR-271/S1}
- **GIVEN** a fixture product whose root pin is in the `lagrange_source/1` form, pinned to commit A of a fixture framework, and `LAGRANGE_PATH` naming a clone of that framework at commit B, with no `deps/lagrange`
- **WHEN** `mix deps.get` and then `mix deps.loadpaths` run in the product
- **THEN** both exit 0, `mix.lock` is byte for byte what it was, and `deps/lagrange` does not exist

#### Scenario: without the variable the pin is the git dependency {#platform/FR-271/S2}
- **GIVEN** the product of S1 with `LAGRANGE_PATH` unset
- **WHEN** `mix deps.get` runs
- **THEN** `deps/lagrange` is checked out at commit A and `mix.lock` names the URL and A

#### Scenario: the upgrade rewrites a literal pin {#platform/FR-271/S3}
- **GIVEN** a product whose root `mix.exs` holds `{:lagrange, git: URL, ref: A, manager: :make, app: false, compile: false}`
- **WHEN** `lagrange_kernel.upgrade` runs
- **THEN** the entry reads `{:lagrange, lagrange_source(git: URL, ref: A)}`, the file defines `lagrange_source/1` once, and a second run changes nothing

#### Scenario: a literal pin is named {#platform/FR-271/S4}
- **GIVEN** the product of S3 before the upgrade
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs
- **THEN** it names `mix.exs` and the line of the literal entry, and after the upgrade it names nothing for that entry

#### Scenario: the pin command reads and bumps the new form {#platform/FR-271/S5}
- **GIVEN** a fixture product whose root pin is `{:lagrange, lagrange_source(git: URL, ref: A)}`, with `LAGRANGE_PATH` unset, and a pushed commit B of the fixture remote
- **WHEN** `mix lagrange.upgrade B` runs
- **THEN** the entry reads `{:lagrange, lagrange_source(git: URL, ref: B)}`, `lagrange_source/1` is unchanged, and `mix.lock` names B

### Requirement: `platform/FR-272` - a pin bump moves only to a pushed ref and writes only its own checkout

Before it writes any file, `mix lagrange.upgrade <ref>` SHALL refuse a
ref that no branch or tag of the pin's `git:` URL holds, exiting non-zero
with a message naming the URL, the ref and the push that would publish
it, and SHALL refuse the same way, naming the error, when the URL cannot
be read. Before its first fetching step, it SHALL replace a `deps` or
`_build` of the product's checkout that is a symbolic link by a copy of
the directory the link resolves to, and SHALL leave that directory
unchanged; `--dry-run` SHALL report the replacement and make none.

#### Scenario: an unpushed ref is refused before anything changes {#platform/FR-272/S1}
- **GIVEN** a fixture product pinned to commit A of a bare fixture remote, and `LAGRANGE_PATH` naming a clone of it holding commit C on a local branch that the remote lacks
- **WHEN** `mix lagrange.upgrade C` runs
- **THEN** it exits non-zero naming the remote's URL, C and `git push`, and `mix.exs`, `mix.lock` and `deps/` are unchanged

#### Scenario: a pushed ref passes the check {#platform/FR-272/S2}
- **GIVEN** the product of S1 after C is pushed to a branch of the remote
- **WHEN** `mix lagrange.upgrade C` runs
- **THEN** the pin names C and the check printed no refusal

#### Scenario: an unreachable remote is refused with its error {#platform/FR-272/S3}
- **GIVEN** the product of S1 with its pin's URL naming a path that does not exist
- **WHEN** `mix lagrange.upgrade A` runs
- **THEN** it exits non-zero naming the URL and git's error, and no file changed

#### Scenario: a linked deps is copied before the fetch {#platform/FR-272/S4}
- **GIVEN** a product worktree whose `deps` and `_build` are symbolic links to the main checkout's, and a pushed ref C whose packages pin another dependency version than the main checkout's lock
- **WHEN** `mix lagrange.upgrade C` runs in the worktree
- **THEN** the worktree's `deps` and `_build` are directories of its own, the main checkout's `deps`, `_build` and `mix.lock` are byte for byte what they were, and the worktree's lock names the new version
