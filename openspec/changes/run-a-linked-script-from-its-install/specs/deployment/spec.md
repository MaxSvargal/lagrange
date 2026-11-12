## ADDED Requirements

### Requirement: `deployment/FR-351` - a linked script runs from its install

Where the `toolchain` role links the pinned executables into its link directory (`deployment/FR-248`), an executable that is a regular file starting with `#!` SHALL get a two-line wrapper there instead, `#!/bin/sh` then `exec '<install path>' "$@"`, with mode 0755; a binary or a link SHALL keep the link. A wrapper or a link to another file SHALL be replaced without writing through a link, and a second converge SHALL change nothing. The read-back SHALL, as each link account under an environment holding only `HOME` and `PATH`, resolve each executable through its link or wrapper to its install, and run `node`, `npm`, `npx`, `elixir` and `mix` with `--version` and `erl` with `-noshell -eval 'halt().'` where the installs carry them, failing the converge naming the account and the executable when one exits non-zero.

#### Scenario: a script that finds its files by its own directory runs from the link directory {#deployment/FR-351/S1}
- **GIVEN** a node install whose `bin/npm` is a script that reads `$(dirname "$0")/../lib/npm-cli`, and a link directory where an earlier converge linked it
- **WHEN** the role converges, then converges again
- **THEN** `npm --version` run from the link directory under an empty environment exits 0, the install's `bin/npm` is unchanged, and the second run reports `changed=0`

#### Scenario: an executable that cannot run fails the converge {#deployment/FR-351/S2}
- **GIVEN** a converged link directory whose node install has lost `lib/npm-cli`
- **WHEN** the role converges
- **THEN** the converge fails naming the account and `npm`
