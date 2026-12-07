# Process Principles

The process principles `gatehouse_openspec` ships as defaults, with the
process gates and Governance.

Owned numerals: III, VIII, IX, X, XI, XII, XIII

A repository states its own principles in `openspec/principles.md` under
any numeral this line does not list, or under its own prefix, and both
files bind. A repository heading that reuses an owned numeral with
another title replaces the template's principle only through a declared
override with a reason; `mix openspec.check` refuses it otherwise.
Numerals are permanent. A repository's amendment records live beside its
own principles.

## Core Principles

### III. Declarative Domain Modeling (Ash-First)

Domain behavior MUST be expressed as Ash resources, actions, policies, changes, validations,
and calculations — not as ad-hoc functions layered beside them.

- Business logic MUST live inside named, specific actions rather than generic CRUD plus
  external service modules.
- Callers MUST invoke behavior through domain code interfaces, not by hand-building queries
  and changesets at call sites.
- Authorization MUST be expressed as Ash policies. Web, agent, and job layers MUST NOT
  reimplement authorization decisions.
- Reusable change, validation, preparation, and check logic MUST live in named modules, not
  anonymous functions inlined into resources.
- Before writing or modifying domain code, the applicable Ash usage rules MUST be consulted.
  Framework conventions are not to be assumed from memory.

**Exclusivity — the DSL is the specification for what it can express.** *(Added 2.0.0.)*
Where a behavior can be declared in the Spark DSL — an attribute, type, constraint, identity,
relationship, policy, multitenancy setting, or state machine — the DSL is its specification,
and no prose document may restate it.

- A specification document MUST NOT contain a requirement that duplicates a declared fact. A
  scenario asserting a declared constraint ("an invalid email is rejected") is a defect in
  the specification, not coverage.
- Specification sections generated from introspection MUST be regenerated, never hand-edited.
  They are fenced by `<!-- ash-derived:start -->` / `<!-- ash-derived:end -->` markers.
- Every public action MUST carry a `description`. Descriptions are introspectable, so this is
  what lets the DSL carry its own prose rather than needing a parallel document.
- Escape hatches — manual actions, generic actions with arbitrary bodies, custom
  `Ash.Resource.Change` and `Ash.Resource.Preparation` modules — fall outside introspection's
  reach and are therefore the one place drift can re-enter. Each MUST be declared in its
  change's contract and MUST carry prose requirements and scenarios.

**Mechanism**: a derived-section check among the product's `mix precommit` steps fails when a
derived section is stale or a public action lacks a description, and the agent harness refuses
edits landing inside a derived region. Where the product has both, this clause is mechanically
enforced rather than review-enforced. What the check cannot see is the reviewing agent's to read
(Principle X).

**Rationale**: A declarative domain is machine-readable. Agents that generate, refactor, and
verify applications need a domain model they can inspect and reason about, and policies that
hold no matter which layer calls in. The exclusivity clause is the half that makes this hold
under a specification system: an Ash resource is already a machine-readable, executable
specification, so a prose document restating it creates two sources of truth for one fact —
and the prose one is always the stale one. This is not a hypothetical failure mode; it is the
predictable result of adopting any spec framework on top of a declarative domain without
saying which one wins.

### VIII. Specification-Driven Delivery

Features MUST progress through specification before implementation, and specifications MUST
distinguish what the system *does* from what someone proposes to change. *(Artifact contract
restated 2.0.0 — see the Sync Impact Report for why this is MAJOR.)*

**Two spaces, never one.**

- `openspec/specs/<capability>/spec.md` is the **source of truth**: how the system behaves
  today. It is amended only by archiving a completed change, never by direct edit.
- `openspec/changes/<change-id>/` holds a **proposal**: what someone intends to change.
  Specs inside a change are **deltas** (`## ADDED` / `## MODIFIED` / `## REMOVED`
  Requirements), not restatements, so parallel changes touching one capability do not conflict.
- `openspec/adr/` holds architectural decisions. They outlive the change that produced them
  and MUST NOT be archived inside one, or every future proposal re-litigates them.

**Capabilities map 1:1 to `Ash.Domain`.** A capability directory corresponds to exactly one
domain module. Capabilities with no domain — the sandbox runtime, the generation pipeline,
preview session behavior — are prose-primary, and this document acknowledges they carry a
weaker guarantee than the declarative ones. That asymmetry is stated rather than hidden.

**Requirement and scenario IDs are namespaced and permanent.** The corpus convention holds:
an ID is derived from its text, not its containing directory, so merged or relocated content
keeps its origin ID forever. `008-FR-013a` remains `008-FR-013a` wherever it lands. This is
what makes `005-test-platform`'s compile-time traceability gate buildable, and it is what
gives the loop a stable criterion identity to fingerprint repeat failures against.

**Every change carries a machine-checkable contract.** `contract.yaml` states the resource-level
delta — attributes, actions, arguments, policies, multitenancy, invariants — in a form that
introspection can check the implementation against. Prose requirements cover only the residue
Principle III's exclusivity clause leaves to them.

- Requirements MUST be testable. Ambiguities MUST be resolved and recorded, never settled
  silently in code.
- Assumptions made in lieu of asking MUST be recorded in the proposal's Assumptions section.
  An unrecorded assumption is the defect; asking about every detail is merely annoying.
- Implementation MUST be traceable to specification: work that satisfies no stated requirement
  either updates the specification or does not ship.
- Each priority-ordered user story MUST be independently testable and deliver value on its own.

**Rationale**: A platform whose implementers include agents needs machine-readable intent. The
change from a flow-forward `specs/<NNN>-<slug>/` layout to a source-of-truth-plus-delta model
is not cosmetic: the previous layout scattered intent across numbered feature folders with no
document describing the system as it currently stands, which is precisely the condition that
produced the 2026-07-28 restructure and consolidation — three mechanisms independently
specified five times over, each reaching a separately-derived answer. A source of truth makes
that class of duplication visible at authoring time rather than at review time.

### IX. Test Oracles Must Be Independent Of The Implementation

A test written by the same agent that wrote the code under test is not evidence. Every
mechanical check MUST derive its expected result from a source independent of the
implementation it judges.

- An agent-authored test MUST NOT be the sole oracle for agent-authored code. At least one
  independent oracle MUST cover each behavior the platform gates on.
- Independent oracles are: invariants and properties written by a human, acceptance criteria
  derived from a spec, adversarial assertions that attempt a forbidden act and require it to
  fail, comparison against a previously verified baseline, and — added 2.0.0 — **assertions
  generated mechanically from the declared domain**, such as a cross-tenant access matrix
  derived from `Ash.Resource.Info`. A generated matrix cannot be narrowed by the agent whose
  code it judges, which makes it independent in the sense this principle means.
- *(Amended 2026-09-03.)* Behavior that can be stated as an invariant MUST be tested as a
  property over generated inputs rather than as a fixed set of examples, so an implementation
  cannot satisfy the check by matching the examples it was shown. Where a seeded loop over a
  deliberately chosen input set is the better instrument — a small hostile alphabet, an
  enumerable domain — that choice MUST be stated in the test rather than left as an absence.
- *(Amended 2026-09-03.)* Test-suite adequacy for agent-authored business logic MUST be audited
  by deliberately introducing faults and confirming the suite detects them, at two cadences that
  do different jobs. Per change, the agent MUST inject a fault into the logic it just authored,
  confirm the scoped suite goes red, restore, and record the mutant and its catcher. On a
  recurring schedule, the audit MUST run mechanically over agent-authored business logic as a
  tracked trend. A surviving mutant is a defect in the oracle, not a gap in coverage, and
  coverage MUST NOT be reported as evidence of adequacy on its own.
- *(Added 2026-09-03.)* An image is not an oracle. Golden screenshots and pixel comparison MUST
  NOT gate behavior: they fail on rendering differences that are not defects and pass on flows
  that no longer work, which inverts the signal exactly where attention is scarcest. Browser
  tests MUST assert the business process — the acts a user performs and the state the product
  claims after each one — and appearance MUST be gated by conformance against a published value:
  a token snapshot, a computed style, measured geometry, an accessibility threshold.
- *(Added 2026-09-03.)* Intermittent failure is a defect in the test, and MUST be fixed as one.
  A test MUST wait on a state predicate, never on elapsed time, a retry until green, or a raised
  timeout, all of which convert a real signal into a slower pass. Where no predicate can be
  stated, the assertion MUST be removed and its absence recorded, rather than left for the team
  to learn to re-run.
- Test layer is not the governing variable. A unit test with an independent oracle is stronger
  evidence than an end-to-end test whose expected result was copied from the implementation's
  observed output.

**Rationale**: When one model writes both an implementation and its test, a defect in the logic
silently becomes the expected value in the assertion, and the test can never detect the fault it
exists to catch. Published evaluation of agent-generated tests finds exactly this circularity —
tests and implementation reinforcing each other and providing false confidence. Because this
platform mass-produces both code and tests from the same models, oracle independence is the
property that makes verification mean anything. Distribution across the pyramid is a consequence
of this rule, not a substitute for it.

### X. Agents Propose Intent; They Never Amend It

*(Added 2.0.0.)* An agent implementing against a specification MUST NOT modify that
specification, its acceptance criteria, its contract, or these principles. Where a
requirement is wrong, contradictory, or unsatisfiable, the agent MUST write a Spec Change
Request and stop.

**Authority is enforced in the execution path, not in the prompt.** Write access to
`openspec/specs/**`, `openspec/changes/*/contract.yaml`, and `openspec/principles.md` MUST be
denied to the implementing agent by tool permissions. Under the Mechanism Rule a
prompt-level instruction here is a proposal, not a rule.

**Arbitration authority scales with blast radius.**

| Decision | Arbiter |
|---|---|
| Task ordering and decomposition | the implementing agent |
| Approach within an approved contract | an independent agent, logged |
| Criterion wording, no behavior change | an independent agent, human notified |
| Requirement scope, or any behavior change | a human, or the reviewing agent within Principle X's limits |
| A principle in this document | a human; architecture review |

A Spec Change Request MUST state explicitly whether intended behavior changes. "Clarification"
that changes what the system does is a requirement change and MUST be routed as one.

**Runs are bounded, and boundedness is enforced outside the agent.** An implementation run MUST
carry independent limits on iterations, wall-clock time, spend, and per-invocation timeout. An
unbounded implementation loop is a defect, on precisely the grounds the Eval discipline gate
already states for eval runs.

**Stuck work freezes; it does not retry.** Three consecutive failures against the same
criterion — fingerprinted by criterion ID, not by prose — MUST freeze that work and escalate. A
detected contradiction between two criteria MUST halt immediately without a further attempt.
Repeated disagreement between an implementing agent and a verifying agent over one criterion
means the criterion is ambiguous; it MUST be resolved by disambiguating the criterion, never by
strengthening one side's prompt.

**People own the specification; agents own the code.** *(Amended 2026-11-05.)* Six roles
act on a change: a person, an orchestrator, the runner and three agents. An agent the loop runs
(planner, implementer or reviewer, and any session or subagent marked as an agent) proposes
intent and writes code; it never approves and never writes an approved contract. The runner is
deterministic code. An orchestrator, the chat session that drives the loop for a person,
approves what needs no person. A person decides only the escalation list: a change to these
principles or the product's OpenSpec configuration; an unresolved reviewer finding or a
contradiction between specifications; a contract that widens the blast radius beyond its
proposal or touches tenant isolation, money or quantity semantics, security or data deletion;
a production deploy or a push to a remote; spending over the weekly budget or lifting a budget
hold. A staging deploy, its failure and a staging pause are not on the list; they are the
orchestrator's. The runner, not the orchestrator, addresses each item from the item alone: a
listed item goes to the person and any other queues for the orchestrator, which may pass one
to the person but may not keep a listed one from them. The orchestrator puts each such case
to the person as one question with options and a recommendation. A person also answers asks,
decides a Spec Change Request the reviewing agent may not decide, reviews results, and amends
these principles. A person writes no code. Code is written by an implementing agent and judged
by the gates and by an independent reviewing agent on a model other than the implementer's, and
the runner archives a change whose gates and review passed. A person may review any change's
result after it lands, and may reject it. Blast radius sets how much judging a change gets
before it lands, not who writes it: a change to tenant context propagation, sandbox boundaries,
credential handling, billing and metering, or data offboarding lands only after that review, a
mutation run over its diff, and a person's acceptance of its result. An agent may draft such a
change's specification under Principles I and II. Every change is approved by name, by a
person or by the orchestrator. The plan (design, tasks and contract) carries that approval
under the person's written rule `plan_approval: auto` when the reviewing agent finds nothing
and the contract names nothing the proposal and specifications do not; any finding returns the
plan for a decision. Approval is a permission boundary: an agent never approves, and no one
edits an approved contract by hand. A contract reaches its place only through the approve
command, which moves the proposed contract, sets the status and records who approved (person
or orchestrator) and under which rule. The command refuses an agent actor, and the status
check refuses an agent's diff that approves a change. One gap stays: nothing in the command
tells an orchestrator's call from a person's keystroke; the orchestrator is trusted to name
itself and to escalate what the list above names.

**The reviewing agent decides a Spec Change Request within limits.** *(Amended 2026-11-05.)*
Before a request reaches a person, deterministic checks run on the change with the request
applied: the specification validates, no requirement id collides, and no scenario is removed
without a replacement. Then a reviewing agent that cannot write, on the model that did not
write the request, accepts it, rejects it or asks for a revision. The runner applies an
accepted request in one commit naming the request, its evidence and the reviewer, and the
change's finish then runs mutants over its diff. A person decides instead when the reviewer
rejects twice or cannot decide; when the request edits a file outside its change, a requirement
already archived, or a principle; when the change's blast radius is `critical`; when the
reviewer marks it as touching tenant isolation, money, security or lost data; or while a breaker
holds (too many accepted requests in a day, or people reverting accepted ones). The reviewer
never writes, so it never judges a request of its own.

**Escalation is non-blocking, and human-authored means ratified, not deferred.** An agent that
hits a question only a human can settle MUST record it — a Spec Change Request in the change
folder, and a note on the task it blocks — and MUST then continue with every task that does not
depend on the answer. It halts the whole run only when proceeding under any assumption would be
unsafe, or would make the work useless if the answer came back the other way. Likewise, a
human-authored task is one whose artifact a human must *ratify*: the agent drafts the amendment,
puts it where the task says it goes, ticks the task, and reports plainly that it awaits
ratification. It does not leave the task unticked as a silent block.

*(Amended 2026-09-09; the record, including its statement of the trade, is in
the repository's amendment records.)* The guarantee is that an agent does not
grade itself: drafting an amendment and saying so is not self-grading, approving it is, and
approval stays with the human.

**Rationale**: Version 1.2.0's nine principles governed agents *inside the product* — generating
tenant applications, running in sandboxes — and said nothing about the agents that build the
platform, even as those agents came to write a growing share of it. The asymmetry was visible in
1.2.0's own text: "an unbounded eval run is a defect" was stated plainly, while an unbounded
implementation loop was not. The specific failure this prevents is the terminal form of the
self-grading problem Principle IX already names: an agent with write access to a specification
will, when stuck, edit the specification to describe what it built. That converts a failing loop
into a passing one by moving the goalposts, and it corrupts the record of intent rather than a
single verdict — which is strictly worse than a lenient evaluator, because the evidence that
something went wrong is destroyed along with the requirement.

### XI. Reuse Before You Build; The Search Is An Artifact

*(Added 2.0.0, carried from the platform's prior constitution at its matured form.)* Default to
configuring, vendoring, or wrapping an existing self-hostable open-source solution before
writing new infrastructure. A subsystem may be built in-house only when no viable option
satisfies Principle XII, or when it is domain logic no library implements.

**The search is mandatory and its result is an artifact — "I didn't find one" is only credible
if it is written down.** Before any change proposes writing code that implements a *general,
non-domain capability*, its `design.md` MUST carry a decision record naming (1) the candidate
libraries actually evaluated, by package name, with the ecosystem searched; (2) for each, the
disqualifying reason or "adopted"; and (3) if none was adopted, what specifically the in-house
implementation does that no candidate did. **A decision record naming zero candidates is not a
reuse analysis and MUST fail the Constitution Check** — the correct outcome of a genuine search
that found nothing is a record listing what was searched and rejected, never an empty section.

**Scope test.** The rule binds *general* capabilities: parsing, serialization, date/time,
retry/backoff, rate limiting, caching, validation, diffing, schema handling, file watching,
cryptography, auth, ID generation, queueing, state management, text search, and their kin. It
does **not** bind code whose logic *is* the product — the agent router's sequencing, sandbox
isolation policy, tenant-scoping rules, the generation and refinement loop, stack-adapter
contracts. When it is unclear which side a capability falls on, the search is required: a search
concluding "build it" costs one paragraph, and skipping one costs a subsystem.

**Three anti-patterns, each disqualified with its reason:**

- **Hand-rolling around a dependency already in the tree.** Two behaviors for one concern drift
  independently. Check what is installed before searching outward.
- **Reimplementing to avoid a library's unused surface.** "It does more than we need" is an
  engineering concern to measure, not a disqualifying reason.
- **Reimplementing because integration looked harder on day one.** A first-day effort comparison
  is not evidence; maintenance, edge cases, and security patches accrue to the in-house version
  alone. Only a stated, concrete incompatibility disqualifies a candidate.

**Cryptography, authentication, and session handling are absolute.** These MUST NOT be
implemented in-house under any justification. There is no Complexity Tracking entry that makes
this compliant.

**Rationale**: Version 1.2.0 performed this analysis and never stated the rule behind it. Its
Technology Constraints record a genuine, careful search — muzak rejected on license and staleness,
muex named as early-adopter risk, propcheck flagged GPL-3.0, `ash-project/evals` correctly
identified as scoped to something else — which is exactly the artifact this principle makes
mandatory. What was missing is the forcing function. The prior wording of this rule, before it
matured, bound only rejections an author *chose* to record, which left the far more common failure
silently compliant: not rejecting a library for a bad reason, but never looking for one and
writing a few hundred lines a maintained package already covers. That failure is unfalsifiable in
review, which the Mechanism Rule identifies as the condition under which any rule degrades.

### XII. Dependency Sovereignty: Self-Hostable, and OSS

*(Added 2.0.0, merged from the platform's prior Principles IX and X. Confirmed 2026-08-22 that
"the platform's managed cloud" means infrastructure the operator controls, so this carries
rather than reverses.)*

**Self-hostable.** Every component of the production path — the deploy target for tenants'
generated applications, object storage, the platform database, billing and metering,
observability — MUST be operable on infrastructure the operator controls. A managed SaaS
dependency MUST NOT become a hard runtime dependency of the production path. A hybrid model
where the data plane self-hosts but a control plane remains vendor-hosted does **not** satisfy
this principle and MUST be treated as SaaS.

**OSS.** Every adopted dependency in the production path MUST be genuinely open source and
self-hostable without a paid license unlocking core functionality.

- Source-available licenses restricting redistribution, modification, or competing-service use
  (BSL, Elastic License variants) are acceptable only for non-production tooling, and MUST be
  flagged explicitly where used.
- Network-copyleft licenses (AGPL and kin) are disqualifying for any component embedded into or
  served alongside this platform, unless a commercial license is deliberately purchased and
  recorded.
- Non-commercial or no-derivatives licenses (CC-BY-NC, CC-BY-ND and kin) are disqualifying
  outright and are not exemptible.
- "Open core" tools whose self-hosted path requires an enterprise license for basic deployment
  MUST be treated as failing this bar.
- **GPL-family licenses in the platform's own dependency tree require a deliberate, recorded
  decision** rather than being adopted by default. `propcheck` is the standing example.

License and self-hostability MUST be verified against the registry at adoption time, not taken
from a package's prose description.

**Rationale**: The operator's markets and constraints — data residency, payment-rail
availability, infrastructure ownership — require full self-hosting; a tool that is "mostly"
self-hosted but retains a SaaS control plane reintroduces exactly the outage and compliance risk
self-hosting was chosen to eliminate. License violations discovered late are expensive to unwind
under deadline, and checking at adoption time is far cheaper than at audit. Version 1.2.0 dropped
both rules while continuing to apply them case by case; stating them makes the next application
checkable rather than dependent on whoever happens to be reviewing.

### XIII. Extract, Don't Invent; The Platform Grows From Its Consumers

Code belongs in a package (`packages/*`) when it is generic: a
mechanism any product could use, which names no product's concept. The
platform offers it as a capability, and each product builds its own
feature on it. It is built with a real use, never ahead of every use.

1. **Generic is platform.** A part goes to the platform as a capability
   when it passes all four tests, whether or not a second product uses
   it yet: (a) its interface names no concept of one product, no entity,
   screen, plan or wording of it; (b) it is mechanism, not policy, so
   what differs between products arrives as a behaviour, a callback or a
   declared value (rule 5); (c) a different product could use it
   unchanged, and the proposal says how; (d) it ships in the change that
   gives it its first consumer, with the contract suite every
   implementation runs (`keep-the-core-compact`, rule 5). A part that
   mixes mechanism and policy is split: the mechanism moves and the
   policy stays in the product. A part that fails a test stays in the
   product, and a part whose shape is still unclear stays there marked
   `one (incubating)`. A proposal at `level: platform` names its first
   consumer by a file that exists, and either a second consumer or a
   `Generic:` line with the different product's use. *Mechanism:*
   `verification/FR-058`.
2. **Thinnest primitive.** The package ships what its consumers run,
   and no option or function that no named consumer uses. *Mechanism:*
   `platform/FR-040` (unused exports and options; a ceiling on options).
3. **Deep, not wide.** A small interface over a large implementation.
   Surface grows only when a named consumer asks for it. *Mechanism:*
   the per-context export ceilings (`ops/baselines/context_exports`) and
   FR-040's options ceiling.
4. **Escape hatch.** A product can drop below the primitive, to the
   adapter, the Ash resource or plain LiveView, without forking the
   package. *Mechanism:* the `Escape hatch:` line `verification/FR-058`
   requires. Review judges it.
5. **Behaviour is code.** A package takes behaviour as modules,
   behaviours and callbacks. It never takes rules, expressions, scripts
   or step lists held as data and interpreted at run time. Values (rates,
   presets, styles) are data; decisions are code. *Mechanism:*
   `platform/FR-041`.
6. **Configuration is explicit.** A package reads `Application` env in
   its Config module only. Everything else takes options from its
   caller or from the product's declaration. *Mechanism:*
   `platform/FR-042`.
7. **Duplication of product-shaped code is allowed, and reversal is
   normal.** Two products may each keep their own copy of code that
   fails rule 1's tests until a third use shows the common shape. Code
   that passes them is not copied into a second product; it moves to
   the platform. Moving a primitive back into the products that use it
   is an ordinary change, not a failure. This rule never covers a copy
   of platform code; rule 8 does. *Mechanism:* none needed. The rule
   permits; it does not constrain.
8. **Extend, never copy.** When a product needs behaviour the platform
   almost has, the fix is a platform extension point that the product
   contributes to, never a product copy or patch of platform code. Every
   point is declared in one spec requirement that states who contributes,
   how contributions
   merge (lists append in the order kernel, registered extensions,
   product, host, and are never replaced; maps merge and refuse a
   conflict), how a contribution is validated and refused, its tier, and
   the contract test a product runs. An agent reads the catalog before
   it writes product code next to a platform seam. A copy that must ship
   before its point exists is an exemption with an owner, an end date and
   the follow-up that removes it. *Mechanism:* `platform/FR-264` (copies),
   `platform/FR-265` (declarations) and `platform/FR-268` (the catalog),
   drafted in `extend-the-platform-never-copy-it`. Until they land, this
   rule is review-enforced.
9. **A capability lives where its callers run.** A capability that only
   the platform runs, because it needs tenancy, declared secrets,
   connections or the host, is a platform package. A capability that an
   application which leaves the platform also runs (a generated or
   exported application, which depends on nothing of the platform) is an
   open package with no platform dependency; the platform package and
   the application both take it at one version, and the platform adds
   only what needs the platform: tenancy, secrets, connections, screens.
   A fix then reaches every caller by a version bump. *Mechanism:* the
   layer check of `platform/FR-255`; the open package's place is
   review-enforced.

**Rationale.** The inner-platform effect (a configurable system that
reimplements the platform beneath it) comes from generalising a
product's policy, not from moving a mechanism early. Counting products
answers the wrong question: a sign-in link, an order's states or a
reminder's job are generic on their first use, while one product's
pricing rules stay specific however many products copy them. Rule 1's
four tests ask what the part is. References:

- separation of mechanism and policy (Wulf et al., *HYDRA*, 1974;
  Raymond, *The Art of Unix Programming*);
- ports and adapters (Cockburn), which rule 5's behaviours are;
- the thinnest viable platform and the platform as a product
  (Skelton and Pais, *Team Topologies*), and the paved road with an
  escape hatch (rule 4);
- consumer-driven contract tests, which rule 1 (d) asks for;
- Ousterhout's deep modules (*A Philosophy of Software Design*);
- Rails and Basecamp's extract-from-the-application practice, and
  Metz's "duplication is far cheaper than the wrong abstraction", which
  rules 1 (d) and 7 keep: a capability is built with a real use, and
  product-shaped code may be copied until its shape is known.

Rules 5 and 6 exist because the cheapest path to a "flexible" platform
is configuration that becomes a language. In Elixir, behaviour and
callbacks keep the extension point compiled and checkable.

## Development Workflow & Quality Gates

**Specification gate**: `openspec-explore` resolves ambiguity and produces no artifacts;
`openspec-propose` produces the change folder; the contract and prose deltas are authored
before implementation; `openspec-apply-change` implements against them; and
`openspec-archive-change` folds the delta into the source of truth. **Archive is the commit
point of the specification** and belongs to the runner or a human, never to the
implementing agent.

**Constitution Check**: every change MUST evaluate itself against all thirteen principles before
implementation. Any violation MUST be recorded in Complexity Tracking with the specific need it
serves and why the simpler alternative was rejected. Undocumented violations block the change.

**Reuse-search gate (Principle XI)**: the Constitution Check verifies Principle XI by reading
`design.md`, not the change's self-assessment. A change whose Principle XI row says "no new
infrastructure" while its tasks introduce a hand-rolled general capability fails this gate. A
task that says "implement X" for a general capability with no package named and no record is a
specification defect, not work to execute. Adopting an unplanned package *during* implementation
is expected and permitted — the gate forces the search, not its conclusion — provided the
adoption is written back into `design.md` in the same change.

**Sovereignty gate (Principle XII)**: every newly adopted dependency records its license and
self-host path, verified against the registry rather than the package's prose. A GPL-family
dependency requires an explicit recorded decision.

**Exclusivity gate (Principle III)**: no prose requirement may restate a declared attribute,
constraint, identity, policy, or multitenancy setting. Derived sections MUST be current.
Mechanism: the product's derived-section check, in `mix precommit`.

**Authority gate (Principle X)**: an unattended run declares its blast radius and its caps
before starting, and starts only for an approved change. A change touching tenant
context, sandbox boundaries, credentials, billing, or offboarding lands only after the review,
the mutation run and the person's acceptance Principle X names. Every escalation is a Spec Change Request in the
change folder, never a direct edit, decided by the reviewing agent or a person as Principle X
says — and, per the amendment above, an escalation blocks the task it names, not the run: work
that does not depend on the answer continues.

**Code gates**: `mix precommit` and `mix prepush` (the steps are the aliases in `mix.exs`;
`prepush` runs the suites) MUST pass before merge. Compiler warnings are failures, not noise.

**Schema changes**: Ash resource changes MUST be followed by `mix ash.codegen` with a
descriptive lower_snake_case name so migrations stay generated, not hand-written. An *unexpected*
migration — one `mix ash.codegen --check` reports but the change's contract did not declare — is
a specification violation, not a routine regeneration.

**Testing discipline**: domain behavior is tested through code interfaces. Authorization is
tested with `Ash.can?`. Tests MUST use globally unique values for identity attributes to stay
safe under concurrency. Cross-tenant leakage tests are mandatory for tenant-scoped features. Per
Principle IX, every gated behavior MUST have at least one oracle not authored by the agent that
wrote the code, and invariant-shaped behavior MUST be expressed as properties over generated
inputs. Suites are weighted toward tests asserting externally observable behavior, because those
are the hardest to write tautologically — not because a pyramid shape is mandated.

**Browser discipline** *(added 2026-09-03)*: a test that drives the product in a browser exists
to prove a business process, and states it as acts and the state claimed after each act. Golden
screenshots and pixel comparison MUST NOT be used as oracles; appearance is gated against
published values instead. A browser test that fails intermittently is a defect in the test and
MUST be repaired by waiting on a state predicate — never by a sleep, a retry, or a raised
timeout. Mechanism: review-enforced, plus the agent harness's rejection of a diff that loosens a
check. There is no linter for a sleep in a test.

**Test-adequacy audit**: agent-authored business logic MUST be audited by introducing faults and
confirming the suite fails, at two cadences. Per change, the implementing agent injects a fault
into the logic that change authored, confirms the scoped suite goes red, restores it, and records
the mutant and the test that caught it in `tasks.md` — cheap, because the target is the diff and
the suite is already scoped. On a recurring schedule, the audit runs mechanically over the whole
of agent-authored business logic as a tracked trend, not a per-merge gate, so its cost does not
sit on the critical path. A drop in detection rate is a defect in the suite and MUST be addressed
as one. Mechanism: `mix openspec.check`, which fails a change whose behavior-changing task is
ticked without the lines the product's `.gatehouse.exs` names under `openspec: [tick_requires:]`,
and `mix gatehouse.mutate`, which applies a fixed
operator set to a diff or a named module, file or function, writes the record from a killed
mutant, and with `--report` writes each module's survivor rate. Both halves exist because neither
is sufficient: the record proves a claim was made, and no parser can distinguish a claimed
injection from a performed one, while `mix gatehouse.mutate` measures the suite without asking anyone. Each carries a
recogniser self-test, because a parser or an operator set that has rotted passes everything in
silence.

## Governance

This document supersedes all other development practices, conventions, and habits. Where this
document and any other guidance conflict, this document wins.

**The Mechanism Rule** *(added 2.0.0)*: a rule stated in this document without an enforcement
mechanism — a permission boundary, a hook, a compiler or linter failure, a gate that reads an
artifact rather than a self-assessment — is a **proposal to add one**, not a binding rule. Where a
rule's mechanism does not yet exist, this document MUST say so plainly rather than describe the
rule as enforced. One gap is recorded: Principle X's reviewing agent, its decision of Spec
Change Requests, the runner archive and the runner's addressing of escalation items are drafts
(the coding-loop changes) until they land, and until then a person archives a change after its
gates and decides every Spec Change Request, and the orchestrator brings each listed item to
the person. Resolved markers are listed in
the repository's amendment records, without their tokens, so `git grep` for a
marker stays a working check. This rule is placed in Governance rather than among the
principles because it governs all of them.

**Amendment procedure**: amendments MUST be proposed as a change to this file, stating the
principle affected, what specifically disqualified the prior choice or now qualifies the new one,
the rationale, and the migration impact on existing specifications, changes, and code. An
amendment takes effect when merged, and its Sync Impact Report MUST list every dependent artifact
requiring update. An amendment record MUST include an honest statement of the trade where the
change reduces a guarantee — describing two non-equivalent configurations as equivalent is
prohibited, and no dependent document may claim otherwise.

**Versioning policy**: semantic.
- MAJOR: a principle is removed, or redefined in a backward-incompatible way — including a change
  to an artifact contract that invalidates existing plans.
- MINOR: a principle or section is added, or existing guidance materially expanded.
- PATCH: clarifications, wording, non-semantic refinements.

**Compliance review**: every change MUST pass its Constitution Check before implementation. Every
review MUST verify compliance with the principles the change touches. Complexity that violates a
principle MUST be justified in writing or removed — "it was faster" is not a justification.
