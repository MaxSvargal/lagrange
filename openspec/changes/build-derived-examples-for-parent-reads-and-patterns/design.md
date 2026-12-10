## Context

`Generated.base/3` builds the `:ok` base example of an action that no companion covers: a `given` list (each required parent, then the row for a non-create) and an input from `Ash.Generator`, with references to the given rows. `Given.seed/4` fills each required `belongs_to` that the row's attributes leave unset by seeding a fresh parent.

## Decisions

### 1. Thread the parent into the row

`given/2` builds the row's attributes with `source_attribute => {:given, parent_name, destination_attribute}` for each parent that `parents(resource, fields)` returns. These are the parents whose key the input carries. `Given.seed_given/4` already resolves references in order, and the parents come before `:row`, so the row lands under the parent the input names. A read filtered by `variant_id == ^arg(:variant_id)` then finds its row. The another-tenant control finds it for the member and none for the other tenant.

Rejected: matching the input to the row's parent after seeding. The input is drawn before any seeding, and the references already flow from parent to input.

### 2. Generate strings for `match:`

`Generator.of/2` handles a `:string` that has `match:` by compiling the regex source into a StreamData generator, for this subset: literals, escaped literals, character classes and ranges (`[a-z0-9-]`, `\d`, `\w`), `.`, groups with alternation, the quantifiers `? * + {n} {n,m}`, and the anchors `^ $ \A \z`. It filters each draw with `Regex.match?/2` and tries at most 20 draws. Identity uniqueness reuses the existing draw-index salt and re-draws until the value is new. A pattern that uses lookaround, backreferences or named classes outside the subset raises from the compiler. `ungenerable/2` and `unseedable/1` keep reporting it, naming the construct: `attribute :slug: the generator cannot draw \1 in its match: pattern`.

Rejected: a per-resource `verification do value(:slug, ...) end` override as the only path. That makes products write a value for every patterned attribute. It can come later for patterns outside the subset.

### 3. A real operator in the default product

`ExamplesProduct.actor(:operator, _)` calls `Lagrange.Operators.Commands.create/1`, or the Ash action behind it, with `authorize?: false` and a unique email. That runs the house-tenant change and returns the loaded operator.

## Risks

- A product whose derived bases were skipped as unbuildable starts running them. New failures there are real findings, but they land on the product's next pin raise. Mitigation: the run summary says which actions moved from unbuildable to built.

## Forward review

### Related changes

- `verification/FR-059` (derived domain suites) and `verification/FR-1233` (the examples product): both extended, not replaced.
- `report-what-the-kit-could-not-check`: its `Unchecked` summary is how a product sees an action move from not built to built.

### Options

Two-way door: each part is test-kit code only; reverting it returns the actions to not built, and products' skips still apply.

### Load and time budget

At most 20 draws per patterned string per example, at compile time of the suite; no runtime cost in products.

### Complexity

One small regex-to-generator compiler in `generator.ex`, one reference map in `given/2`, one clause in the default product.

### Resource bounds

Draws are capped at 20 per value; quantifiers `* +` are bounded to 16 repeats.

### Recursion and re-entry

The compiler recurses over the parsed pattern only, bounded by its length. Parent threading follows the existing order of `given`, with no cycles.

### Failure and degraded mode

A pattern outside the subset, or 20 failed draws, reports the action as not built with the construct named; nothing fails louder than today.

### Security and tenancy

Threading the parent makes the `another_tenant` control stronger: the member's read finds its row, so the other tenant finding none proves isolation instead of passing vacuously. The operator is created with `authorize?: false` in test only.

### Public interface

No new options. `Lagrange.Examples.Generator.of/2` accepts a `:string` with `match:`; the not-built reason text for an undrawable pattern changes.

### Observability

The derived suite's summary lists the actions that are not built and why; the count is the metric.

### Second and third step

A `verification do value(attr, generator) end` override for patterns outside the subset; then let generic actions declare their tenant and policy so the kit can derive them.
