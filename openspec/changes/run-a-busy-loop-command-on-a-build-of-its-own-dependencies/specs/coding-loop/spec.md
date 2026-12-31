## ADDED Requirements

### Requirement: `coding-loop/FR-12496` - a busy loop command runs on a build of its own dependencies

When no seat compiles the build of a `mix lagrange.loop` command, `lagrange-mix` SHALL run it on the newest cached build
of the repository whose dependencies are those of the checkout's `mix.lock`, and on no other. With no such build the
command SHALL wait for a seat, and its message SHALL name the dependencies it found no build of. A command that never
waits for a seat (`coding-loop/FR-2170`: the read-only ones, `mix help` and the prunes of this machine) SHALL run on such a
build too, a read-only loop command first on the checkout's own `_build` when its stamps name the checkout's HEAD and
`mix.lock`; with neither it SHALL run on the newest cached build of any tree and say so on stderr. The cache SHALL keep
the newest build on main's `mix.lock` beside its four newest builds, at most one build more.

#### Scenario: a build of other dependencies is not taken {#coding-loop/FR-12496/S1}
- **GIVEN** every seat busy and a cached build of the repository on another `mix.lock`
- **WHEN** `mix lagrange.loop gc` runs with no wait allowed
- **THEN** it exits 75, names the dependencies of the checkout's `mix.lock`, and nothing ran on that build

#### Scenario: the newest build of the same dependencies is taken {#coding-loop/FR-12496/S2}
- **GIVEN** every seat busy, a newer cached build on another `mix.lock` and two older ones on the checkout's
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** it runs on the newer of the two

#### Scenario: a read-only command answers at once {#coding-loop/FR-12496/S3}
- **GIVEN** every seat busy and a cached build on another `mix.lock`
- **WHEN** `mix lagrange.loop status` runs, then again with a cached build on the checkout's `mix.lock`, then again with a fresh `_build`
- **THEN** the first runs on the other build with a line on stderr, the second on the fitting build and the third on the checkout's own, both silent, and no seat is asked

#### Scenario: the build of main outlives newer ones {#coding-loop/FR-12496/S4}
- **GIVEN** two old cached builds on main's `mix.lock` and four newer ones of other trees
- **WHEN** a seat sends a build of a fifth tree
- **THEN** the cache holds its four newest builds and the newer of the two on main's `mix.lock`
