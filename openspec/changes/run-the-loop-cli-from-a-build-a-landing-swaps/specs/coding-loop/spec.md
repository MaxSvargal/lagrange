## ADDED Requirements

### Requirement: `coding-loop/FR-2119` - the loop CLI answers from an installed build a landing swaps atomically

After each landing on a host that runs a loop checkout, the host SHALL compile the landed tree of that checkout once,
into a build directory named by the tree, and SHALL then point the checkout's `current` build link at it with one
atomic rename. It SHALL keep the two newest builds and every build a running VM holds, and remove the others. The
`lagrange-loop ARGS` entry SHALL run the loop's command line from the `current` build with the checkout as its root,
SHALL load no Mix project, SHALL take no build lock and SHALL compile nothing; a call SHALL use the build it resolved at
its start to its end, whatever the link points at later. With no `current` build the entry SHALL exit 69 naming the
build directory and the command that makes one, and SHALL start no compile. `mix lagrange.loop` SHALL keep its
behaviour.

#### Scenario: a call during a compile answers from the last build {#coding-loop/FR-2119/S1}
- **GIVEN** a fixture checkout with a `current` build of tree A and a process holding the checkout's build lock while it compiles tree B
- **WHEN** `lagrange-loop status` runs
- **THEN** it exits 0 within 10 seconds, prints tree A's status, and no file under the checkout's `_build` changed

#### Scenario: a swap does not tear a running call {#coding-loop/FR-2119/S2}
- **GIVEN** a `lagrange-loop log` call started on build A
- **WHEN** the installer points `current` at build B before the call ends
- **THEN** the call ends 0 with every module loaded from build A, and the next call loads from build B

#### Scenario: old builds are removed, held ones kept {#coding-loop/FR-2119/S3}
- **GIVEN** builds A, B, C and D installed in that order and a running VM holding A
- **WHEN** D becomes `current`
- **THEN** A, C and D remain and B is gone

#### Scenario: no build is said and nothing compiles {#coding-loop/FR-2119/S4}
- **GIVEN** a checkout with no `current` build
- **WHEN** `lagrange-loop inbox` runs
- **THEN** it exits 69 naming the build directory and the install command, and no compiler process started
