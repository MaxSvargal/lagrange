## ADDED Requirements

### Requirement: `platform/FR-317` - a raise lane moves one pin and hands on only a green lane

`mix lagrange.loop raise DEP [--to SHA]`, run in a consumer's checkout,
SHALL raise the consumer's pin of the git dependency DEP to SHA, by
default the dependency's target: the commit of `green` on the dependency's
internal mirror the estate names (on the dev server the bare repository
under `/srv/git`, the remote `dev1`), never a public host such as GitHub,
or of `main` when that mirror has no `green`. A pin whose `git:` URL names
another host SHALL have that URL moved, in the same `raise` step, to the
URL the estate gives for the internal mirror. It SHALL work in a new lane worktree on the branch
`lane/pin-DEP-SHORT` (SHORT the first 8 characters of SHA) cut from the
consumer's base tip, and SHALL run four steps in this order: `raise`,
which moves the `ref:` of DEP in the root `mix.exs` and the DEP line of
`mix.lock` together to SHA, through `mix lagrange.upgrade SHA` when DEP is
`lagrange` (`platform/FR-075`, `platform/FR-130`) and through `mix
deps.update DEP` otherwise; `deps.get`; `precommit`, the consumer's commit
gate; and `hand`. When every step passes it SHALL commit the lane once,
with the trailer `Pin-Raise: DEP OLD..SHA`, and hand it on: push it to the
consumer's mirror as `PREFIXpin-DEP-SHORT` when the consumer sets the
intake prefix of `coding-loop/FR-599`, else enqueue the lane branch in the
consumer's land queue. When a step fails it SHALL commit nothing and hand
nothing on, SHALL leave the consumer's base branch, `mix.exs` and
`mix.lock` as they were, SHALL remove the lane worktree and its branch,
and SHALL keep one open inbox item keyed `pin-raise:DEP` that names SHA,
the first failing step and the last lines of its output; a raise of DEP
that passes SHALL close that item. Before any step, writing nothing, it
SHALL refuse a SHA that is not a descendant of the pinned commit, and a
DEP the root `mix.exs` does not pin by a git `ref:`, naming the pin and
the form of `platform/FR-271`. The steps of `mix lagrange.upgrade` SHALL
be reported under their own names, so the first failing step of a
Lagrange raise may be an upgrader.

#### Scenario: a green raise is handed to the train {#platform/FR-317/S1}
- **GIVEN** a fixture consumer with a bare mirror whose `main` pins commit A of a bare fixture dependency, the dependency's mirror with `green` at G, a descendant of A, intake prefix `train/` and a stub precommit that exits 0
- **WHEN** `mix lagrange.loop raise dep` runs in the consumer
- **THEN** the consumer's mirror holds `train/pin-dep-` and G's first 8 characters, whose one new commit changes only `mix.exs` and `mix.lock` to G and carries `Pin-Raise: dep A..G`, the consumer's `main` is unchanged, and no `pin-raise:dep` item is open

#### Scenario: a red precommit keeps the old pin and names the step {#platform/FR-317/S2}
- **GIVEN** the consumer of S1 and a stub precommit that prints `1 test failed` and exits 1
- **WHEN** the raise runs, and then runs again
- **THEN** the consumer's mirror holds no new branch, its `main` still pins A in `mix.exs` and `mix.lock`, the lane worktree and branch are gone, and one `pin-raise:dep` item names G, step `precommit` and `1 test failed`; after the second run there is still one item, and a later run with a precommit that exits 0 closes it

#### Scenario: a consumer without an intake enqueues the lane {#platform/FR-317/S3}
- **GIVEN** the consumer of S1 with no intake prefix
- **WHEN** the raise passes
- **THEN** the consumer's land queue holds one entry for `lane/pin-dep-` and G's first 8 characters, and nothing was pushed to the consumer's mirror

#### Scenario: a target that is not ahead or a pin that is not a ref is refused {#platform/FR-317/S4}
- **GIVEN** the consumer of S1, once with `--to` a commit that is not a descendant of A, and once with the dependency declared by `path:`
- **WHEN** the raise runs
- **THEN** each exits non-zero before any step, naming the pin, and in the second case the `ref:` form; no worktree, branch or item exists

#### Scenario: a dependency without green is raised to its main {#platform/FR-317/S5}
- **GIVEN** the consumer of S1 whose dependency's mirror has no `green` and whose `main` is at M, a descendant of A
- **WHEN** `mix lagrange.loop raise dep` runs with no `--to`
- **THEN** the handed lane pins M and its trailer reads `Pin-Raise: dep A..M`

#### Scenario: a Lagrange pin is raised through the upgrade {#platform/FR-317/S6}
- **GIVEN** a fixture product whose root pin is `{:lagrange, lagrange_source(git: URL, ref: A)}` with `LAGRANGE_PATH` unset, a fixture framework mirror whose `green` is G, and a stub precommit that exits 0
- **WHEN** `mix lagrange.loop raise lagrange` runs
- **THEN** the handed lane's `mix.exs` reads `lagrange_source(git: URL, ref: G)`, its `mix.lock` names G, and the reported steps hold the upgrade's `pin` and `precommit` steps before `hand`

#### Scenario: a pin to a public host is raised from the internal mirror {#platform/FR-317/S7}
- **GIVEN** a fixture product whose root pin is `{:lagrange, lagrange_source(git: PUBLIC, ref: A)}`, PUBLIC a bare fixture repository standing for GitHub whose `main` is A, an estate naming the internal mirror INTERNAL for `lagrange`, INTERNAL's `main` 323 commits past A with `green` at G, and a stub precommit that exits 0
- **WHEN** `mix lagrange.loop raise lagrange` runs with no `--to`
- **THEN** the handed lane's `mix.exs` reads `lagrange_source(git: INTERNAL, ref: G)`, its `mix.lock` names INTERNAL and G, its trailer reads `Pin-Raise: lagrange A..G`, and PUBLIC was never fetched
