
# SCR-001: six moved requirements are modified by open changes with no order against this change

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

## Trigger

Signature: contradiction
Criterion: `testing/FR-059`, `testing/FR-295`, `testing/FR-298`, `testing/FR-301`, `testing/FR-901`, `testing/FR-935`
Iterations affected: 0 (found by the overlap scan drafted as `verification/FR-1137`)
Cost to date on this criterion: $0.00

## Current text

`.openspec.yaml`:

```yaml
depends_on: []
```

`specs/gates/spec.md` ADDS `testing/FR-059`, `FR-295`, `FR-298`,
`FR-301`, `FR-901` and `FR-935` with the text of `main`, and
`specs/testing/spec.md` REMOVES them.

Overlap scan of 2026-11-06 over every local `lane/*` branch and `main`,
open changes only, each change read from its newest lane copy. This
change is approved, 0 of 8 tasks, newest copy on `main`.

| Id | Other change | Its status | Its branch |
|---|---|---|---|
| `testing/FR-059` | `give-every-ratchet-an-owner-and-an-end` | in-progress, 8/10 | `lane/unstuck` |
| `testing/FR-059` | `budget-the-ratchets-with-headroom` | approved, 13/17 | `lane/ratchets` |
| `testing/FR-295` | `run-the-products-suites-in-the-canary` | in-progress, 4/4 | `lane/archive-prep` |
| `testing/FR-295` | `speed-up-the-dev-loop` | in-progress, 21/29 | `lane/speed` |
| `testing/FR-298` | `close-the-ratchet-and-surface-follow-ups` | approved, 0/9 | `lane/unstuck` |
| `testing/FR-301` | `tighten-ratchets-and-produce-derived-files` | approved, 4/7 | `lane/ratchets` |
| `testing/FR-901` | `speed-up-the-dev-loop` | in-progress, 21/29 | `lane/speed` |
| `testing/FR-901` | `share-the-machine-between-heavy-runs-and-agents` | draft, 0/9 | `lane/agent-throughput` |
| `testing/FR-935` | `speed-up-the-dev-loop` | in-progress, 21/29 | `lane/speed` |
| `testing/FR-935` | `share-the-machine-between-heavy-runs-and-agents` | draft, 0/9 | `lane/agent-throughput` |

## Why the loop cannot satisfy it

Design D4 handles the race in either order at archive time, by rerunning
the move script or moving a block in the archive commit. Nothing records
which order applies, so neither the overlap check nor the person reading
the roadmap can tell, and D4's list names only four of the seven
modifiers (`stop-a-push-that-breaks-a-product` has archived since).
If this change archives after a modifier without the rerun, `gates`
receives the old text and the modifier's edit is lost.

## Fault layer

Spec

## Proposed replacement

Order: the three modifiers that are in progress and near their end land
first; this change lands next; the four that have not started, or wait
on unstarted work, land after it. This change has three approved
dependants (`keep-one-flake-ledger-and-owned-quarantines`,
`scan-changed-projects-with-sobelow-at-precommit`,
`give-every-repository-one-gate-ladder-and-lane-worker`), so it should
not wait on `make-the-gates-agree` (0 of 10) through `budget` and
`tighten`.

| Lands before this change | Lands after this change |
|---|---|
| `give-every-ratchet-an-owner-and-an-end` | `budget-the-ratchets-with-headroom` (its SCR-001) |
| `run-the-products-suites-in-the-canary` | `close-the-ratchet-and-surface-follow-ups` (its SCR-001) |
| `speed-up-the-dev-loop` | `tighten-ratchets-and-produce-derived-files` (its SCR-001) |
| | `share-the-machine-between-heavy-runs-and-agents` (draft, edited) |

`.openspec.yaml`:

```yaml
depends_on: [give-every-ratchet-an-owner-and-an-end, run-the-products-suites-in-the-canary, speed-up-the-dev-loop]
```

`specs/gates/spec.md`: under `## ADDED Requirements`, four blocks are
replaced by the text of the change that lands before this one. This is
what D4's rerun of the script would write once those changes archive.
`FR-298` and `FR-301` keep `main`'s text, since their modifiers land
after. `specs/testing/spec.md` is unchanged.

`testing/FR-059`, the text of `give-every-ratchet-an-owner-and-an-end`:

```markdown
### Requirement: `testing/FR-059` — a ceiling or baseline overflow is reported and never fails a gate

Every `*.ceiling` file and every `ops/baselines/*.tsv` file, with
`surface.baseline`, `docs/agents/rules.count` and the byte and unenforced
ceilings of the agent docs, holds a measured number. When a measure is over
its row or has no row, `precommit`, `prepush` and `mix openspec.check` SHALL
print it as a finding, SHALL end that step `warned`, and SHALL NOT fail the
gate for it. A reviewer reads the findings
and decides; a gate SHALL NOT block on a ceiling. The rows SHALL keep
recording the measure and SHALL fall when a gate writes them. A raised value
or a new row SHALL need no trailer, annotation or exempt row, and no count of
raising commits SHALL be checked.

A check that grades correctness SHALL keep failing: compile, format, credo,
tests, OpenSpec structure, telemetry declarations, the tier table, source
reads, framework subjects, forbidden domain edges, uncited or dangling doc
rules. A debt row past its end date or without an owner (`testing/FR-929`)
SHALL fail too: its date is a person's commitment, not a measure.

#### Scenario: an app's counts over their rows are reported {#testing/FR-059/S1}
- **GIVEN** an app whose `slow` and `support_lines` rows are below their measured counts
- **WHEN** the product tests are checked
- **THEN** both findings are marked reported, the step ends `warned` without failing the gate, and the report names each count and row

#### Scenario: a package's counts over their rows are reported {#testing/FR-059/S2}
- **GIVEN** a package whose `lines` row is below its measured test lines
- **WHEN** the package tests are checked
- **THEN** the finding is marked reported, and the step ends `warned` without failing the gate

#### Scenario: a rule still fails {#testing/FR-059/S3}
- **GIVEN** a doc rule with no citation and an `(unenforced)` count over its ceiling
- **WHEN** `docs.rules` runs
- **THEN** the uncited rule is an error and the count is a printed note

#### Scenario: a domain edge over its baseline is reported {#testing/FR-059/S4}
- **GIVEN** an edge whose measured count is above its baseline row
- **WHEN** the domain graph is checked
- **THEN** the verdict is `warned` and the report names the edge as reported, not failing

#### Scenario: a raised value needs no reason {#testing/FR-059/S5}
- **WHEN** `mix openspec.check` lists its checks
- **THEN** neither "ratchet raises explained" nor "ratchet raise counts" is among them, and no `Ratchet-Raise:` trailer is read anywhere

#### Scenario: an expired debt row still fails {#testing/FR-059/S6}
- **GIVEN** a debt row whose end date has passed and a limit row below its measured count
- **WHEN** the gate runs
- **THEN** the debt row fails the step, and the limit row is only reported
```

`testing/FR-295`, the text of `speed-up-the-dev-loop` as its SCR-001
proposes (that change's text over `run-the-products-suites-in-the-canary`,
with the `testing/FR-1043` exception the living spec holds):

```markdown
### Requirement: `testing/FR-295` — the products are built at Lagrange HEAD

After a push to main lands, the pre-push hook SHALL start a background run that builds each product named in the canary file against the pushed commit. It SHALL fetch the product's dependencies and compile it with warnings as errors, and SHALL stop that product at the first of the two that fails. After a clean compile it SHALL run the product's precommit gate and its test suite, each whatever the other's result, and SHALL report each product's result with every failed step and the Lagrange commit, in its log and its ledger row. A product's failure SHALL be reported and SHALL NOT fail the push, except for a removed package that a product still names (`testing/FR-1043`). A product the canary file declares blocking SHALL instead be built before the push, by the push gate's `canary` step. A blocking product that fails, or that cannot be fetched, SHALL fail the push. A push that does not land SHALL build no product. The next push gate SHALL print the last landed commit's canary result before its first step.

#### Scenario: a broken product is reported {#testing/FR-295/S1}
- **WHEN** a framework change makes a product fail to compile
- **THEN** the run prints that product, the failing step and the Lagrange commit, and the push stays landed

#### Scenario: healthy products pass {#testing/FR-295/S2}
- **WHEN** every product compiles and passes its precommit and its test suite
- **THEN** the run prints an `ok` line per product

#### Scenario: a failed check does not hide the suite {#testing/FR-295/S3}
- **WHEN** a product's precommit fails on a check and its test suite also fails
- **THEN** the run names both the precommit's failed check and `test`, prints the tail of each output, and the push stays landed

#### Scenario: a blocking product fails the push {#testing/FR-295/S4}
- **GIVEN** the canary file declares a product `blocking: true`
- **WHEN** that product fails a step, or cannot be fetched
- **THEN** the push gate's `canary` step fails, naming the product, its step and the Lagrange commit

#### Scenario: no blocking product, no wait {#testing/FR-295/S5}
- **GIVEN** a canary file that declares no product blocking
- **WHEN** the push gate runs
- **THEN** its `canary` step builds no product and passes, printing that the products run after the push

#### Scenario: the run waits for the push to land {#testing/FR-295/S6}
- **GIVEN** a trunk push the hook has accepted, and a remote whose `main` is not yet the pushed commit
- **WHEN** the remote's `main` becomes the pushed commit
- **THEN** the run builds each product then, and when the remote never moves within its limit it builds nothing and says so

#### Scenario: the next push gate prints the last result {#testing/FR-295/S7}
- **GIVEN** a landed commit whose background canary reported a product failing
- **WHEN** a push gate starts in any worktree
- **THEN** it prints that product's line and the commit, marked `warned`, before its first step
```

`testing/FR-901`, the text of `speed-up-the-dev-loop`:

```markdown
### Requirement: `testing/FR-901` — the test and gate load is sized from the machine it runs on

The lane runner SHALL size its load at run time from one budget: the CPU
count scaled by its idle share (never the load average, which disk indexing
inflates), the available memory (macOS `vm_stat` free, inactive and speculative
pages; Linux `MemAvailable`, or a lower cgroup limit), the Docker VM's memory
and CPUs, and the test database's connections. Units SHALL be the smallest of
the CPU bound, the available memory less a reserve divided by the unit's
cost, and the database bound. A unit's cost SHALL be its kind's peak in the
memory baseline, or a conservative estimate when the baseline has none. The
cases SHALL be spread over the units so their total matches the CPU budget,
fewer units with more cases preferred. A unit SHALL start only while live
free memory less the reserve and the costs of units still starting covers its
cost, and always when none runs. An env var SHALL pin each input it names.
The run SHALL print the budget and its binding bound in one line.
`package_repeat`, `product_repeat`, `boundary.packages` and sobelow SHALL take
their units from the same pool.
Across every lane runner on the machine, the running test lanes SHALL NOT
outnumber the CPUs, unless `GATEHOUSE_MACHINE_SLOTS` pins another count. A
lane SHALL wait for a free machine slot before it starts, and a lane that dies
SHALL free its slot.

#### Scenario: memory binds before the CPU {#testing/FR-901/S1}
- **WHEN** the budget is computed for 14 CPUs, 9 GB available, a 2 GB reserve and lanes that peak at 1.5 GB
- **THEN** it gives 4 lanes, says they are memory-bound, and gives each 5 of the 21 cases

#### Scenario: an env var pins the budget {#testing/FR-901/S2}
- **WHEN** the lane count is pinned to 2
- **THEN** the budget gives 2 lanes whatever the machine reports, and says they are pinned

#### Scenario: a unit waits for free memory {#testing/FR-901/S3}
- **WHEN** one unit runs and live free memory is below the reserve plus the next unit's cost
- **THEN** the next unit waits until memory frees or the running unit ends

#### Scenario: a busy CPU bounds by its idle share {#testing/FR-901/S4}
- **WHEN** the budget is computed for 14 CPUs half idle and memory to spare
- **THEN** it counts 7 idle schedulers, 10 cases, and 2 lanes

#### Scenario: two runners share one cap {#testing/FR-901/S5}
- **WHEN** two lane runners on a machine with 4 CPUs each plan 3 lanes and start together
- **THEN** at most 4 lanes run at once across both, and each waiting lane starts when one ends

#### Scenario: a killed lane frees its slot {#testing/FR-901/S6}
- **WHEN** every machine slot is held and one lane's process is killed with `SIGKILL`
- **THEN** a waiting lane starts at once
```

`testing/FR-935`, the text of `speed-up-the-dev-loop`:

```markdown
### Requirement: `testing/FR-935` — heavy runs on one machine take turns

A full run of the test lanes, a push gate, the canary run after a push, a Molecule scenario and a
test's image build SHALL run
one at a time across every worktree on the machine, the second waiting and printing who holds the
lock. Inside a run, its container scenarios and image builds SHALL take turns with each other, so
the Docker VM's peak is the largest of them and not their sum, while its lanes still run side by
side. The lock SHALL be held only by the process doing the work, and the kernel SHALL free it the
moment that process dies, with nothing left for anyone to kill or clean up.
While a heavy run holds the lock, a light run (`mix test`, `mix test.affected` without `--gate`,
a `mix test.lanes` lane set or `mix precommit`) SHALL wait before it starts and a
`mix precommit` SHALL wait before each step, printing who holds the lock, and SHALL take
nothing. A heavy run's own children SHALL NOT wait. `GATEHOUSE_HEAVY_YIELD=0` SHALL skip the wait.

#### Scenario: a second test while one runs {#testing/FR-935/S1}
- **WHEN** a caller holds the lock and a second caller asks for it
- **THEN** the second waits until the first is out, and a first caller that raises still frees it

#### Scenario: a waiter says who it waits for {#testing/FR-935/S2}
- **WHEN** a heavy run asks for the lock another process holds
- **THEN** it prints the holder's label, pid and directory before the holder is out

#### Scenario: a killed holder frees the lock {#testing/FR-935/S3}
- **WHEN** a holder running a fake heavy command is killed with `SIGKILL` while that command lives on
- **THEN** a waiter takes the lock at once, and nothing killed the command or removed a file for it

#### Scenario: a run's children do not wait on the run {#testing/FR-935/S4}
- **WHEN** a child of a holder asks for a whole run, and two of its children each ask for a turn
- **THEN** the first runs at once, and the two turns run one after the other

#### Scenario: a child that outlived its holder queues {#testing/FR-935/S5}
- **WHEN** a holder is dead and a process it started asks for a turn while another run holds the lock
- **THEN** that process waits for the other run

#### Scenario: the heavy commands take it {#testing/FR-935/S6}
- **WHEN** `mix gatehouse.heavy`, `mix test.lanes`, `mix test.lanes --full` or `mix prepush` runs while another run holds the lock
- **THEN** each waits, a `--dry-run` or a lane set does not, and `mix gatehouse.heavy` exits with its command's status

#### Scenario: a Molecule scenario takes a turn and a stub does not {#testing/FR-935/S7}
- **WHEN** `LagrangeHost.Molecule.run/4` runs while another run holds the lock
- **THEN** with a fake `docker` on the path it calls nothing until the lock frees, and with a stub `:runner` it does not wait

#### Scenario: a light run waits for a heavy run {#testing/FR-935/S8}
- **WHEN** a `mix test` starts while another process holds the lock
- **THEN** it runs no test until the lock frees, prints the holder's label, pid and directory, and a second light run waiting beside it does not wait on it

#### Scenario: a precommit stops between steps {#testing/FR-935/S9}
- **WHEN** a heavy run takes the lock while a `mix precommit` is inside a step
- **THEN** that step finishes, the next waits until the lock frees, and with `GATEHOUSE_HEAVY_YIELD=0` it does not wait
```

`design.md`, D4, the paragraph that names the modifiers becomes:

```markdown
The script, not hand copies, answers the race with changes that modify
a moved requirement, and `depends_on` fixes the order.
`give-every-ratchet-an-owner-and-an-end` (`FR-059`),
`run-the-products-suites-in-the-canary` (`FR-295`) and
`speed-up-the-dev-loop` (`FR-295`, `FR-901`, `FR-935`) archive first;
this change depends on them, and its `specs/gates/spec.md` carries their
text. `budget-the-ratchets-with-headroom` (`FR-059`),
`close-the-ratchet-and-surface-follow-ups` (`FR-298`),
`tighten-ratchets-and-produce-derived-files` (`FR-301`) and
`share-the-machine-between-heavy-runs-and-agents` (`FR-901`, `FR-935`)
archive after it and depend on it.
```

The two bullets after that paragraph stay as written.

## Behavior change?

**NO**

The move keeps each requirement's id and text; the text it now carries
is the text the living spec will hold when its dependencies archive,
which D4 already required the rerun to produce. The `depends_on` line
and the four reverse lines record the order D4 left open. No scenario,
contract row, task or test changes.

## Blast radius

coupled
Capabilities affected: testing, gates

## Downstream regeneration required

- [ ] `.openspec.yaml` (`depends_on:`)
- [ ] specs/gates/spec.md (four blocks above)
- [ ] design.md D4 (the paragraph above)
- [ ] contract.yaml: none; task 1.1's `--check` then compares against the merged text
- [ ] tasks.md: none; task 3.1 still moves the four later changes' MODIFIED blocks to their `specs/gates/spec.md`

## Alternatives considered

- This change lands last, after all seven. Rejected: through
  `budget-the-ratchets-with-headroom` and
  `tighten-ratchets-and-produce-derived-files` it would wait on
  `make-the-gates-agree` (0 of 10), and three approved changes wait on
  it.
- This change lands first, before every modifier. Rejected: it would add
  `depends_on` to three changes already in progress, one of them done,
  for a move that has not started.
- Keep D4's order-free rerun. Rejected: the order is invisible to the
  overlap check, which flags all ten pairs until it is recorded.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept the order; depends_on gains the three modifiers that land first, D4 names the order, and the four gates blocks carry those changes' current delta text. Their FR-295 and FR-935 blocks moved on since this SCR (speed-up SCR-001 and SCR-003, commit 4115b91759), so their text is used, not the quoted one; share-the-machine-between-heavy-runs-and-agents no longer exists and drops from the list. Contract and tasks unchanged.
