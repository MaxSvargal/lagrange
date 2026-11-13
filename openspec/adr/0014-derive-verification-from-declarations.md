# ADR 0014: Derive verification from declarations

- **Status:** proposed
- **Date:** 2026-11-14
- **Produced by:** `derive-verification-from-declarations`
- **Applies to:** every Spark DSL package under `packages/**`
  (`lagrange_resource`, `lagrange_engine`, `lagrange_kernel`,
  `lagrange_admin_kit` today), `lagrange_test_kit`, `lagrange_test_kit_web`,
  `lagrange_gen`, `gatehouse`, `lagrange_loop`, and every product built on
  the framework
- **Amends:** the Deferred section of `ship-conformance-kits-with-dsl-packages`.
  Its condition for a law kit contract, "a third declaration-backed kit
  lands and a product calls more than two kits per resource", is met by
  `derive-a-products-tests-from-its-declarations` (matrix, constraint
  refusals, screen actions and laws per resource). Amends the Non-Goal of
  `declare-invariants-once` that "a contract stays record-only in
  production": a product may now choose refusal (section 7). Nothing in
  ADR 0010 or ADR 0012 changes.

## Context

A product on Lagrange writes most of its tests by hand, and most of what
it writes restates a declaration. The platform already derives tests in
several places, each with its own entry point:

- the examples kit (`Lagrange.Examples`, `lagrange_engine/test_kit`):
  companions and example tables (`verification/FR-001`, `FR-015`), a base
  example per action (`FR-059`), derived access and transition refusals
  (`FR-013`, `FR-014`), an outcome property per verified action
  (`FR-016`) and a sequence property per resource (`FR-018`), under one
  property profile (`FR-019`);
- the tenant kits in `lagrange_test_kit`: `TenantIsolation`
  (`testing/FR-296`, `FR-304`), tenantless reads (`testing/FR-1086`) and
  `Seed` (`testing/FR-055`, `FR-1087`);
- the transitions kit (`testing/FR-038`, `testing/FR-1012`), the port
  conformance registry (`verification/FR-037`), the renderer suites
  (`verification/FR-029`) and the router suite (`verification/FR-060`);
- flow contracts: a step's `requires`, `ensures` and `invariant` through
  `Lagrange.Engine.Flow.Checks` (`verification/FR-004`, `FR-008`);
- coverage counters: `mix lagrange_test_kit.untested_actions`
  (`testing/FR-077`), the overlap registry (`verification/FR-033`), the
  lines-per-declaration rows of `ratchet-product-lines-per-declaration`
  and the keyed, down-only rows of `Gatehouse.Bookkeeping`
  (`budget-the-ratchets-with-headroom`);
- proof: the mutation task (`verification/FR-020` to `FR-028`), its
  survivor ceiling step (`gate-on-a-mutation-survivor-ceiling`,
  `verification/FR-1214` to `FR-1216`) and the `Fault-injection:` and
  `Caught-by:` record every behaviour task carries;
- speed: the closure-keyed affected run (`testing/FR-001` to `FR-004`),
  the template database (`testing/FR-078`, `FR-921`) and the fast-default
  kit (`make-tests-fast-by-construction`).

Three facts make these pieces a pile rather than a system. A product must
know each kit by name. Nothing says which declaration facts a kit covers,
so nothing finds a fact that no kit covers. And no derived checker is
itself proven: a kit that passes on every product, faulty or not, looks
the same as one that works. RESHER's experiment of 2026-11-06 measured
the last point: its kit rewrites caught 0 of 10 injected faults
(`make-the-test-kits-catch-a-products-faults`).

The sibling draft `derive-a-products-tests-from-its-declarations`
(lane `testkit-ext`) moves the resource half of the examples kit into
`lagrange_resource`, adds a product module for actors and tenant states,
a pinned access matrix, constraint refusals, a derived-key lock, screen
actions, reachability, a per-gate profile, two refusal helpers, a laws
entry point, idempotent and inverse action laws, and a per-resource
hand-line ceiling. It is the resource DSL's kit. This ADR is the frame it
sits in.

The same gap shows around the tests, counted on the base of this ADR
(`0d7a4bad5`):

- **Contracts.** An action has `ensures`; a flow step has `requires`,
  `ensures` and `invariant`. An action has no precondition, and every
  contract only records in production (`verification/FR-005`).
- **Examples.** The Spark DSLs under `packages/` define 50 entities and 42
  sections; 9 carry `examples:`. Nothing checks that a doctest exists or
  runs.
- **Boundaries.** Packages compile under the boundary compiler; a
  product's Ash domains do not, so one domain reaching into another's
  resource is caught by review or not at all. Many rules in agent files
  and usage rules name no check.
- **Lanes.** The loop's locks are `shape:`, `migration` and `exclusive`
  from the contract (`Lagrange.Loop.Locks`); two lanes on the same
  requirement or the same file start together, and only the trial merge
  finds out.

## Decision

**Verification is derived from declarations by default. A test a person
writes is the remainder, written as a short declaration, and a hand
test survives only for a domain rule no declaration states, under a
ceiling that only falls. The same rule holds around the tests: an
action's contract, a DSL's examples, an architecture rule and a lane's
claim are each one declaration with a check derived from it.**

### 1. One anatomy for every Spark DSL package

Each package that defines a Spark DSL extension ships, in its `test_kit/`
(`testing/FR-928`), one verification kit with six parts:

| Part | What it is | Where it exists today |
|---|---|---|
| Verifiers | compile-time Spark verifiers for every rule decidable from one module (`testing/FR-084`) | each extension |
| Generators | per type and per resource, on `Ash.Generator` and StreamData, never blank where the DSL refuses blank (`verification/FR-017`) | `Lagrange.Examples.Generator`, `Seed.required/1` |
| Law kit | the properties derived from the declarations, each with a key, a requirement id and a declaration mutant (section 4) | `Derive`, `Properties`, `Sequence`, sibling laws |
| Inventory | each declaration fact the DSL can hold, the checker that covers it, and the requirement that checker grades | none |
| `custom` | the escape for a fact no checker covers, carrying a reason and counted | `untested` reasons (`verification/FR-009`), `skip:` |
| Ceiling | a down-only row per declaration for `custom` escapes and for hand-written test lines (section 6) | sibling `hand_lines.ceiling` |

The kit is a module implementing one behaviour in `lagrange_test_kit`,
the package every DSL package already lists as a test dependency. A
product never names a kit: the inventory task finds kits among loaded
modules by the behaviour, and one `use` per domain runs every kit that
covers that domain's extensions. A DSL package without a kit, or a kit
missing a part, is a finding.

### 2. The derivation catalogue

Each derived check reads one declaration and needs nothing else written.

| Derived check | Derived from | Status |
|---|---|---|
| Isolation sweep | Ash multitenancy or `tenant_isolation`; the tenant policy | exists (`testing/FR-296`, `FR-304`, `FR-1086`) |
| Policy matrix, role x action | the actions, the product module's actor kinds and tenant states, Ash policies, checked against a pinned catalogue | sibling (`access.matrix`) |
| Pairwise reduction of the matrix's real calls | the matrix's dimensions: actor kind, tenant state, row state, input class | new |
| State-machine walk | `ash_state_machine` transitions and the `verification` section's `transition` table; model-based sequences with shrinking, plus a reachability walk | exists (`verification/FR-018`), sibling reachability |
| Constraint refusal | `allow_nil?`, length, `match`, `one_of`, min and max | sibling |
| Identity collision | each identity's keys | new |
| Round-trip | each attribute's type: cast, dump, load and read back | new |
| Engine laws as metamorphic relations | declared laws: reversal (a document undone, a flow step compensated), idempotent re-post, order independence of independent documents, conservation of a declared measure | idempotent and inverse in sibling; order independence, conservation and compensation new |
| Screen conformance | the UI declaration that remains: the router's live routes, the generic renderers' declarations, and a screen's control-to-action map | exists (`verification/FR-029`, `FR-060`), sibling screen actions |
| Golden files | a printed form's declaration: its source resource and the volatile fields it names | new |

The permission catalogue is a declaration in its own right. `Ash.can?`
compared with the policy it reads is a tautology (`verification/FR-006`);
the oracle is the committed catalogue (the sibling's `access.matrix`),
reviewed when a cell loosens. A product with its own catalogue module
names it instead of the file.

### 3. The remainder is a short test declaration

What no checker derives is written as rows of the examples table that
exists today (`verification/FR-015`), in the spirit of FIT decision tables
and Gherkin scenario outlines. One addition makes a row a property: a
field may be `draw(generator)`, and the row then runs over drawn values
under the gate's profile, shrinks a failure and prints it as a literal
row ready to paste (`verification/FR-019`). State comes from the tier's
world (section 5) and the case's scope, so a row names only what makes
it different:

```elixir
defmodule MyApp.Stock.WriteOffRules do
  use Lagrange.Examples, for: {MyApp.Stock.WriteOff, :post}

  examples given: [balance: {MyApp.Stock.Balance, qty: 10}], on: :balance do
    :within_stock,  [input: [qty: draw(decimal(min: 1, max: 10))]]  -> :ok
    :over_stock,    [input: [qty: draw(decimal(min: 11))]]          -> {:invalid, :qty}
    :closed_period, [given: [period: :closed], input: [qty: 1]]     -> {:invalid, :period}
  end
end
```

A hand-written `test` block stays legal. It is counted (section 6).

### 4. Every derived checker is proven

- **A declaration mutant per checker.** Each law-kit entry names the
  smallest declaration edit it must catch: drop a policy, widen a
  constraint, add a transition, remove an identity, swap a law's
  measure. The kit's own suite applies each mutant to a fixture
  declaration and fails unless the derived check goes red. An entry
  without a mutant is not a checker.
- **A mutation score on the kits.** The kits' own code is held to a
  survivor-share row by the existing `mutation_ceiling` step
  (`verification/FR-1214`) scoped to the kits' sources, so a weakened
  checker body is found as well as a weakened declaration.

### 5. Performance by construction

- **One world per tier.** The product module's tenants and actor kinds
  (sibling D2) are built once from the accounts and tenancy declarations
  into the tier's template database (`testing/FR-078`), and every run
  clones it. Tests read the world and write in a fresh tenant of their
  own. Per-file person chains and tenant factories go.
- **One scope per test.** The case builds an `Ash.Scope` (`Lagrange.Scope`)
  from the test's tags, so a call takes `scope:` once instead of
  `tenant:`, `actor:` and `authorize?: false`.
- **Bounded runs.** Properties run a small count in precommit and a
  larger one in prepush and the nightly lane, set per gate
  (`verification/FR-019`, sibling `:gate` profile). `Ash.can?` covers
  every matrix cell; real calls cover every pair of dimension values in
  precommit and every cell in prepush.
- **Selection by declaration.** A derived test's closure (`testing/FR-001`)
  is its declaration's source and its kit's, read from xref and the
  inventory. A diff reruns the derived tests of the declarations it
  touched, by subject key, not whole derived suites.
- **Targets are measured.** Each target is recorded as `MEASURED <date>`
  in `docs/agents/measurements.md` by one method: the wall time and test
  count of a product's suite per gate, before and after a stage, on the
  same machine class, median of five runs, with the run's base sha. The
  numbers are the implementation's to write.

### 6. Hand-written lines only fall

A keyed, down-only row per declaration counts the hand-written test
lines that name it and its `custom` escapes. The sibling's per-resource
`hand_lines.ceiling` is that row for resource declarations; the
inventory's declaration keys widen it to flows, forms and screens. A
derived check that replaces a hand test lowers the row; the hand test is
deleted only beside a derived key (`verification/FR-033`). A row rises
only with a `# change:` tail (`budget-the-ratchets-with-headroom` D8).
Gate-tooling tests leave a product when it runs the platform's gates.

### 7. Contracts on actions are the same declaration as their tests

An Ash action declares its contract in the resource's `verification`
section, which already holds `ensures` (`verification/FR-004`):

- `requires :action, {Module, :fun}`: a precondition over the input and,
  for an update or destroy, the record before the write;
- `ensures :action, {Module, :fun}`: a postcondition over the record
  before, the result after and the input;
- the resource's `invariant`: the one `declare-invariants-once` declares,
  not a second form.

The checks take the one path flow steps take
(`Lagrange.Verification.Runtime`, `Lagrange.Engine.Flow.Checks`), so a
step and an action mean the same by `requires` and `ensures`. In dev and
test every check asserts and a violation fails the call. In production
the product chooses, per contract or for all, `:record` (today's
behaviour, `verification/FR-005`) or `:refuse`: the action returns a
field-free error naming the broken check and the database transaction
rolls back. A precondition violation blames the caller, a postcondition
or invariant violation blames the action, in the manner of Racket's
contract blame (Findler and Felleisen 2002).

The law kit reads the same declaration. A derived property draws inputs
from the action's generator, keeps only those `requires` accepts
(`verification/FR-008`), runs the action and holds `ensures` and every
invariant the action can break. A generator that `requires` filters to
nothing fails, so a precondition cannot hide an untested action. One
declaration yields the runtime check, the property and the inventory row.

### 8. Examples live in code and in the docs

- Every public entity and section of a Spark DSL carries `examples:`.
  Spark renders them into the generated DSL docs and the package's cheat
  sheet, so a reader sees a working use of each entity.
- A package's `usage-rules.md` has a generated part, written from its DSL
  docs and examples by the cheat-sheet task (`testing/FR-294`), and a
  hand part that explains why. A product receives both through
  `mix usage_rules.sync` (`verification/FR-055`, `FR-990`).
- Doctests (`ExUnit.DocTest`) are for pure functions only: a doctest on a
  function that reaches a repo, a process or the clock is refused, since
  it is a hidden integration test. Every doctest a package declares runs
  in its suite.
- The checks gate fails on a public DSL entity with no example, on a
  generated part that lags its sources, and on a doctest module the suite
  does not run.

### 9. Architecture rules are fitness functions

A rule that matters is a check, in the sense of Ford, Parsons and Kua
(2017): an automated, objective measure of one architectural property.

- **Boundaries.** Package boundaries are enforced by the boundary compiler
  today (`verification/FR-085`, `FR-088`, `FR-089`). A product's Ash
  domains become boundaries too: each domain exports its code interface,
  and a call from one domain into another's resource module, or a
  relationship across domains that the declaring domain does not export,
  is a compile error. Prior art: Saša Jurić's `boundary` library, which
  Lagrange already uses, and ArchUnit's layer and package rules for Java.
- **Scaffolds are the shortest way.** The generators (`lagrange_gen`, on
  Igniter) write the standard shape: a resource with its `verification`
  section, its examples companion with one row, the product module the kits
  read and the domain's boundary. A freshly generated entity passes every
  gate and the inventory with no `custom` escape.
- **Prose explains, checks enforce.** A rule line in a package's usage
  rules, an agent rules file or a skill carries the name of the check that
  enforces it. A rule without a check is either marked advisory, with a
  reason, or a finding.

### 10. Lanes never overlap

A lane claims what its change touches, and the claim is derived, not
declared by hand:

- **Paths:** each open task's paths, and the tree of a contract app for a
  task that names no path;
- **Requirements:** each requirement its spec deltas modify or remove,
  and each capability whose purpose it changes;
- **Shapes:** the `shape:` and `migration` locks of `coding-loop/FR-016`;
- **Ids:** the requirement ids it reserved, which `id_next` already holds
  centrally (`verification/FR-1105`, `FR-1158`).

Every start path (the loop's watch, a lane started by command and an
orchestrator's lane) asks the same claim check, and a start whose claim
overlaps a live claim is refused with the holder named. Claims lapse
without a heartbeat (`lapse-claims-without-a-heartbeat`). Landing goes
through the one queue (`land-every-lane-through-one-queue`), so an
overlap the claims missed shows up as a refused landing, not a lost
commit.

### 11. What is not derived

- **A rule's expected value.** A tax, a cost method, a price, a rounding
  rule: the declaration says the field exists and its bounds, not the
  number. Deriving it from the code under test is the tautology
  `verification/FR-006` refuses. These are the remainder rows.
- **Whether a declaration is right.** Derivation proves the code does what
  is declared. A wrong policy, a missing state or a wrong constraint
  passes every derived check; the pinned catalogue and review catch it.
- **Cross-resource rules nobody declared.** A reservation under a
  balance, a debit equal to a credit, until `declare-invariants-once`
  gives them a declaration.
- **Concurrency beyond guarded transitions.** One-winner races per guard
  are derived (`testing/FR-038`); lost updates across documents, lock
  ordering and deadlocks are not.
- **External systems.** A port's fake and real suites are conformance
  (`verification/FR-037`); the provider's real semantics, rate limits and
  outages are not derivable.
- **Experience.** Copy, layout quality, accessibility beyond what a
  declaration states, and whether a flow makes sense to the person.
- **Data migrations and backfills**, performance and capacity, and
  security outside declared policies (session handling, CSRF, uploads).
- **Likely invariants are not oracles.** Mined invariants in the manner of
  Daikon may propose a law for a person to declare; they never become a
  check on their own.

## Alternatives considered

- **Keep each kit separate, add an index document.** Rejected: an index
  cannot find an uncovered fact or an unproven checker.
- **Generate test files into the product's tree.** Rejected: generated
  files drift, need review and count as hand lines; derived tests are
  registered at compile time and carry subject keys, as the examples kit
  does now.
- **A full cartesian matrix in every gate.** Rejected by cost: RESHER's
  estimate is about 5,400 cells (sibling, Risks). Pairwise covering
  arrays catch the interaction faults most often seen in practice (Kuhn
  et al. 2004) at a fraction of the calls.
- **Oracle from `Ash.can?`.** Rejected: the policy grading itself.
- **One big law-kit package.** Rejected: ADR 0012 keeps code with its
  consumers; each kit lives with the DSL it reads.
- **Contracts through Norm or TypeCheck.** Prior art only. Both attach
  contracts to function specs; neither knows an Ash action's changeset,
  tenant or transaction, and a second contract language beside the
  `verification` section would split the declaration the law kit reads.
- **Contracts that only record in production, always.** Rejected at the
  owner's request: a product that keeps money or stock may prefer a
  refused write to a recorded wrong one. Recording stays the default.
- **Lane claims declared by hand in `.openspec.yaml`.** Rejected: a hand
  list drifts from the tasks. The change already names its paths, apps,
  resources and requirement deltas.

## Consequences

- A DSL package's change that adds an entity adds its inventory row,
  checker and mutant in the same change, or a `custom` reason.
- A product's first adoption is one product module, one `use` per domain
  and the catalogue file; its hand tests leave as their derived keys land.
- The kits become the platform's most exercised code. Their mutation row
  and declaration mutants are what keep that trust earned.
- An action's contract costs a check function and one line; it returns
  as a runtime check, a property and an inventory row.
- A DSL entity without an example, a doctest on an impure function and a
  rule without its check stop being reviewers' catches and become gate
  findings.
- A product's domains get compile-time boundaries; existing cross-domain
  calls are listed once as opt-outs and fall under `verification/FR-057`.
- Two lanes on one requirement or one path no longer start together; the
  cost is that an independent lane may wait on a coarse claim.
- The sibling draft stays the resource kit; `derive-verification-from-declarations`
  depends on it for the matrix, the lock, constraint refusals, screen
  actions and laws, and does not restate them.

## Grounding

RESHER tree `67ba0cbf`, counted 2026-11-14 by the orchestrator's test
classifier. All figures are approximate: the classifier is accurate to
about 25%.

| Measure | Lines |
|---|---:|
| `*_test.exs` | 80,897 in 270 files |
| `test/support` | 7,087 |
| `lib` | 48,532 |
| Boilerplate outside test blocks | ~25,400 (of it ~4,500 duplicated setup) |
| Non-boilerplate test bodies | ~55,500 |

| Share of non-boilerplate | Lines | Taken by |
|---|---:|---|
| Derivable today: isolation 4.4k, policy 2.55k, validation, identity and CRUD 2.75k, state machine 0.45k, source rules 0.34k | ~10,500 (19%) | existing kits, sibling, sections 2 and 4 |
| Derivable with new declarations: permission catalogue 5.6k, screen declaration 3.8k, field constraints and formats 0.9k, database-role and concurrency isolation 0.8k, inverse and idempotency laws 0.75k, state machine 0.1k | ~12,000 (21%) | sibling matrix and laws, sections 2 and 3 |
| Not derivable: gate-tooling tests 11.3k, hand domain examples 9.0k, hand live flows, owner and record-access conditions | ~33,000 | gate tests leave with the platform gates (section 6); the rest is the remainder (section 3) |

| Boilerplate (exact counts) | Taken by |
|---|---|
| header aliases and imports: 1,989 lines | one `use` per domain or case |
| `tenant:` threading: 1,897 in 127 files; `actor:` 950; `authorize?: false` 435 | the case scope (section 5) |
| sign-in conns: 709 + 337 | `Lagrange.TestKit.SignIn` (`fit-the-test-kits-to-a-products-roles-and-members`) |
| tenant creation: 622 call sites, 38 local copies; person chains ~575 helper lines and 492 `user!` calls | the tier's world (section 5) |
| unique ids: 527 | `Seed` and the generators (`testing/FR-071`) |
| error assertions: 928 | sibling `assert_forbidden/1`, `assert_invalid/2`; table outcomes |
| helper `defp`s: 11,650 lines, top 15 names ~1,800 | world, scope and table rows |

Two signals: a tenant-isolation macro exists in RESHER but only 6 files
use it, and `ash_state_machine` is in 13 resources while tests reach
them only through domain actions. Derived checks that need no per-file
call fix both.

The first target is about 40% fewer non-boilerplate test lines (the two
derivable rows) and most of the 25k boilerplate lines removed through the
case scope and the world, recorded as `MEASURED` when a stage lands.

## References

- Claessen, K. and Hughes, J. (2000). QuickCheck: a lightweight tool for
  random testing of Haskell programs. ICFP 2000.
- Hughes, J., Pierce, B. C., Arts, T. and Norell, U. (2016). Mysteries of
  Dropbox: property-based testing of a distributed synchronization
  service. ICST 2016. (Stateful, model-based testing.)
- Hughes, J. (2016). Experiences with QuickCheck: testing the hard stuff
  and staying sane. In A List of Successes That Can Change the World,
  LNCS 9600.
- Papadakis, M. and Sagonas, K. (2011). A PropEr integration of types and
  function specifications with property-based testing. Erlang Workshop
  2011.
- Löscher, A. and Sagonas, K. (2017). Targeted property-based testing.
  ISSTA 2017.
- MacIver, D. R., Hatfield-Dodds, Z. et al. (2019). Hypothesis: a new
  approach to property-based testing. Journal of Open Source Software
  4(43).
- MacIver, D. R. and Donaldson, A. F. (2020). Test-case reduction via
  test-case generation: insights from the Hypothesis reducer. ECOOP 2020.
  (Integrated shrinking.)
- Chen, T. Y., Cheung, S. C. and Yiu, S. M. (1998). Metamorphic testing:
  a new approach for generating next test cases. Technical report
  HKUST-CS98-01.
- Chen, T. Y., Kuo, F.-C., Liu, H., Poon, P.-L., Towey, D., Tse, T. H. and
  Zhou, Z. Q. (2018). Metamorphic testing: a review of challenges and
  opportunities. ACM Computing Surveys 51(1).
- Cohen, D. M., Dalal, S. R., Fredman, M. L. and Patton, G. C. (1997). The
  AETG system: an approach to testing based on combinatorial design.
  IEEE TSE 23(7).
- Kuhn, D. R., Wallace, D. R. and Gallo, A. M. (2004). Software fault
  interactions and implications for software testing. IEEE TSE 30(6).
- Lei, Y., Kacker, R., Kuhn, D. R., Okun, V. and Lawrence, J. (2007).
  IPOG: a general strategy for t-way software testing. ECBS 2007. (The
  algorithm behind NIST ACTS.)
- Kuhn, D. R., Kacker, R. N. and Lei, Y. (2013). Introduction to
  Combinatorial Testing. CRC Press.
- Law-checking kits: the Haskell QuickCheck class-law libraries such as
  `quickcheck-classes` (Hackage), and Typelevel's `cats-laws` with
  Discipline for Scala. Each ships a type class's laws beside the class.
- Java Community Process: every JSR ships a Technology Compatibility Kit
  that an implementation must pass to claim the specification.
- Ernst, M. D., Cockrell, J., Griswold, W. G. and Notkin, D. (2001).
  Dynamically discovering likely program invariants to support program
  evolution. IEEE TSE 27(2).
- Ernst, M. D., Perkins, J. H., Guo, P. J., McCamant, S., Pacheco, C.,
  Tschantz, M. S. and Xiao, C. (2007). The Daikon system for dynamic
  detection of likely invariants. Science of Computer Programming 69.
- DeMillo, R. A., Lipton, R. J. and Sayward, F. G. (1978). Hints on test
  data selection: help for the practicing programmer. IEEE Computer
  11(4).
- Jia, Y. and Harman, M. (2011). An analysis and survey of the development
  of mutation testing. IEEE TSE 37(5).
- Petrović, G. and Ivanković, M. (2018). State of mutation testing at
  Google. ICSE-SEIP 2018.
- Memon, A., Gao, Z., Nguyen, B., Dhanda, S., Nickell, E., Siemborski, R.
  and Micco, J. (2017). Taming Google-scale continuous testing. ICSE-SEIP
  2017. (TAP.)
- Machalica, M., Samylkin, A., Porth, M. and Chandra, S. (2019).
  Predictive test selection. ICSE-SEIP 2019.
- Gligoric, M., Eloussi, L. and Marinov, D. (2015). Practical regression
  test selection with dynamic file dependencies. ISSTA 2015.
- Newcombe, C., Rath, T., Zhang, F., Munteanu, B., Brooker, M. and
  Deardeuff, M. (2015). How Amazon Web Services uses formal methods.
  Communications of the ACM 58(4).
- Mugridge, R. and Cunningham, W. (2005). Fit for Developing Software:
  Framework for Integrated Tests. Prentice Hall. (Decision tables.)
- Wynne, M. and Hellesøy, A. (2012). The Cucumber Book. Pragmatic
  Bookshelf. (Scenario outlines.)
- Feathers, M. (2004). Working Effectively with Legacy Code. Prentice
  Hall. (Characterization tests, the basis of golden files.)
- Meyer, B. (1992). Applying "Design by Contract". IEEE Computer 25(10).
  And Meyer, B. (1992). Eiffel: The Language. Prentice Hall.
- Findler, R. B. and Felleisen, M. (2002). Contracts for higher-order
  functions. ICFP 2002. (Blame.)
- Ford, N., Parsons, R. and Kua, P. (2017). Building Evolutionary
  Architectures: Support Constant Change. O'Reilly. (Fitness functions.)
- Jurić, S. `boundary`: compile-time boundaries for Elixir projects
  (Hex package). ArchUnit: architecture rules as unit tests for Java
  (archunit.org). Prior art for section 9.
- Norm (Elixir data specification and contracts) and TypeCheck (Elixir
  runtime type checks from specs), Hex packages. Prior art for section 7
  only.
