# ADR 0004: a backend adapter may be read for what it observes, and must not be where a platform concept is defined

- **Status:** accepted
- **Date:** 2026-09-04
- **Produced by:** `move-what-is-not-the-cli-out-of-the-cli`, design decision D6
- **Applies to:** `Lagrange.ModelAccess.Backend.DelegatedCli` and its submodules,
  `Lagrange.ModelAccess`, and every module outside
  `Axonn.Agents.Roles.Model.Delegated.Cli` that reads them
- **Replaces:** the "Model provider access" Technology Constraint in
  `openspec/principles.md`
- **Answers:** `openspec/questions/001-provider-abstraction-after-the-http-ban.md`

## Context

The Technology Constraint read:

> no agent level may be hard-wired to one provider's SDK as its execution
> harness. Provider-specific SDKs MAY sit behind the abstraction as adapters
> where a provider's native tooling offers a genuine capability advantage, but
> MUST NOT become the load-bearing orchestration layer. *(Recorded here rather
> than as a principle: `ash_ai` and Jido already occupy the abstraction slot
> structurally.)*

**Its justification is dead.** The parenthetical is the whole reason it was a
constraint rather than a principle, and `ash_ai` was removed at D106. Nothing
occupies the abstraction slot structurally any more.

**Its concern is live, but it names the wrong thing.** The constraint watches
for a provider's SDK becoming "the load-bearing orchestration layer". That is
not what happened. MEASURED 2026-09-04 at `34cfad05`, and re-measured on this
branch:

| | Count |
|---|---|
| Code sites naming `Backend.DelegatedCli` outside the driver, before | 26 across 12 modules |
| Driver sites (`Agents.Roles.Model.Delegated.Cli`) | 23 |
| The adapter | a 270-line facade of `defdelegate`s over five submodules, 3,486 lines |
| Prose references to the adapter across the tree | ~42 |

⚠️ The proposal that opened this change measured **13 sites across 9 modules**
and a 2,445-line monolith. Both numbers were stale before the first task ran,
and the change's own first task caught it (`scr/001`). The figures above are the
ones this ADR rests on.

The adapter was not orchestrating. It was **a definition site for things that
were not its own**: the platform's no-output deadline, the funding-source
vocabulary, the usage-accounting shape, the invocation-identity origins, and the
parser for the CLI's event stream. Nine modules that are not the driver reached
*through a backend adapter* to get concepts that belong to the platform —
`Lagrange.Metering` asked a CLI adapter what a funding source is; `Axonn.Design`'s
port asked it how to read a text delta.

That is a different failure from the one the constraint describes, and the
constraint's wording would not have caught it. An adapter can be perfectly
non-load-bearing as orchestration while being the only place a platform
vocabulary is written down.

## Decision

**A backend adapter may be read for what it observes. It must not be where a
platform concept is defined.**

The two clauses do different work, and both are load-bearing.

**"Must not be where a platform concept is defined"** is the prohibition. An
operational bound, an attribution vocabulary, a usage shape, the meaning of an
event — these are the platform's, and they live in `model-access` (or the domain
that owns them), where every caller including the adapter reads them on the same
terms. This change moved five such concepts out.

**"May be read for what it observes"** is an explicit permission, and it is not
a loophole. What a provider's binary is, which version of it is installed, what
its version floor is, what env var names it forwards, what its output stream
looks like on the wire — these are facts about that provider and nowhere else.
There is no platform concept hiding inside "which version of `claude` is
installed on this host". A module that needs such a fact reads the adapter
directly.

Routing those reads through a wrapper whose only function is to keep the
adapter's name out of a search is **explicitly rejected**. It produces the same
coupling with ceremony, and it makes the dependency harder to see rather than
easier — which is the opposite of the goal.

## How this is enforced

Not by a review habit. `model-access`'s contract carries an **enumerated
allowlist**: the six sites permitted to read the adapter, by module, function
and arity, asserted in
`apps/axonn/test/contract/only_the_driver_names_the_adapter_test.exs`. A seventh
reader fails the build and has to argue for itself in the diff.

The test parses the AST rather than searching the text, because prose must
neither trip the assertion nor satisfy it — the adapter is named ~42 times in
documentation, including at least once in a bare comment that no backtick filter
would find.

⚠️ **The allowlist has already been wrong once, and the record of how is part of
this decision.** It was first ratified naming five readers when the tree held
six (`scr/002`, then `scr/003`). The missing one was `Guard.command_problem/0`
reading `command/0` — the binary's name — which the permitting clause named
verbatim. The enumeration contradicted the sentence it was enumerating.

The correction was made by the reviewer, on the record, not by the agent the
allowlist was blocking. That distinction is the mechanism, not a formality: an
allowlist a loop may widen when the allowlist inconveniences it is not an
allowlist. If a genuine seventh reader appears, it goes on the list the same
way.

## Consequences

**The domain graph did not thin, and that is not a failure of this decision.**
The proposal predicted that `Metering -> ModelAccess` and `Design -> ModelAccess`
would shrink. MEASURED against `main`: `Metering -> ModelAccess` 2 → 2,
`Design -> ModelAccess` 1 → 1, and `Agents -> ModelAccess` **grew** 9 → 12. The
graph counts references at *domain* granularity, and both the old home and the
new home are inside `ModelAccess`, so a move within the domain is invisible to
it; the growth is three new `alias` lines in modules that now name two or three
`ModelAccess` modules where they named one. Naming concepts separately means
callers name more of them. The coupling that improved was to *the adapter*,
which the allowlist measures directly.

**The adapter stays large, and that is deliberate.** Shrinking
`Backend.DelegatedCli` was a stated Non-Goal. Its line count was never the
complaint; where the platform's vocabulary lived was.

**A second backend kind is not authorised by this ADR.** ADR 0011 authorises
it: D106 is superseded, `kinds/0` is `[:delegated_cli, :api]`, and the four
guarantee levels dropped when `:direct_api` was banned are `:provided` again on
`:api` and asserted as values on both kinds.

## Alternatives considered, and rejected

**Introduce a behaviour with callbacks so callers depend on an abstraction
rather than the adapter.** Rejected as design decision D1. There was one
implementation and no prospect of a second while the HTTP-API ban held (ADR
0011 has since lifted it, and the harness port has two implementations), so the
callbacks would have exactly one implementor and every caller would still be
coupled to the delegated CLI's semantics — with an indirection in between
claiming otherwise. It is the same coupling with ceremony, and it would make the
event-stream module the thing this change argues against.

**Delete the Technology Constraint outright.** Rejected as D6. Its justification
is dead but the reasoning that produced this change would go with it, and the
next person to wonder whether a provider SDK may be depended on would find
nothing. Replacing it keeps the answer and drops the dead premise.

**Keep the constraint and add the rule beside it.** Rejected: the constraint's
parenthetical asserts a structural fact (`ash_ai` occupying the abstraction
slot) that is no longer true, and a binding default nobody can satisfy the
premise of is worse than no default.
