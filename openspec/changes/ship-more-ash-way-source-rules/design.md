## Context

`AshWay.rules/1` reads `source_rules:` for `lib:` globs and a `seams:` file, and builds each rule with `only_in/6`. The seams file maps a rule name to files, as a list or a map of file to reason (`Gatehouse.SourceRules.seam/2`). A rule that is added to the module's list fires in every project that lists `AshWay`, including Lagrange. So a new rule must be opt-in.

## Decisions

- **Opt-in by name.** `rules/1` builds the two existing rules always and each new rule only when `config[:ash_way][:rules]` lists it. Alternative: always on with a Lagrange seam list. That would add a seams entry per Lagrange file that uses `authorize?: false` (dozens) and break every product that lists `AshWay` and has never heard of the rule. Rejected.
- **AST matchers, not regexes.** `authorize?: false` is a keyword pair `{:authorize?, false}` inside a call's options; `use Oban.Worker` is a `use` of that module; a broadcast is a call on `Phoenix.PubSub` or on the product's alias of it; a topic literal is a binary starting with the configured prefix. The existing `raw_ecto` rule is AST for the same reason: prose and strings are not code.
- **Owner files are config, not seams.** A topic module owns topics, so its file holding `Phoenix.PubSub.broadcast` is the standard, not an exception. `topic_files:` and `clock_files:` are subtracted from the scanned files, so a seam always means a deviation and its count is meaningful for a ratchet.
- **`lib_wall_clock`, not `wall_clock`.** `testing/FR-053` already has a `wall_clock` hygiene row with a different scope and a count ceiling. Two rules with one name would make `Gatehouse.SourceRules.names/1` ambiguous and a seams row would key two things. The matcher is shared; the names differ.
- **A rule's message names the replacement from config.** `ash_way: [replace: %{"hand_workers" => "..."}]` lets the product say what to use. The platform has no default text because it does not know the product's worker wrapper.

## Reuse record

- `Gatehouse.SourceRules.only_in/6` with `exact: true`, `seam/2`, `ast/1`: the rule shape, the seams read and the AST matcher. Unchanged.
- `Gatehouse.SourceRules.AshWay` (`raw_ecto`, `read_then_filter`): the module the rules join, and its `rules/1` config path.
- `Gatehouse.SourceRules.TestHygiene` and `LagrangeGen.TestHygiene` row `wall_clock`: the set of clock calls it matches moves to `Matchers.wall_clock/0` and both read it.
- `catalogue-product-standards-with-ratcheted-seams`: a catalogue row may name any of these rules as its gate.
- Considered and rejected: a new `Gatehouse.SourceRules.Bypass` module for the four, since each already belongs to the "Ash way" family in the module doc and shares its config.

## Enforcement

The `source_rules` step runs the rules. A rule hit on a file outside its seams fails; a seam that no longer matches is reported by `only_in/6`.

## Risks / Trade-offs

- **A broadcast through a helper the matcher does not know.** The rule sees only the call's module name. Mitigation: the product names its topic module in `topic_files:`, and a call through it is not matched.
- **`authorize?: false` in a test.** The rule reads `lib:` only; tests use the actor kit.

## Open Questions

- Should `hand_topics` also read `subscribe`? The first consumer's count includes subscriptions; the default here is both.
