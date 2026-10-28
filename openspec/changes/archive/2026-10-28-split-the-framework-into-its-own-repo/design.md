## Context

The product repository's change `split-the-framework-into-its-own-repo`
holds the design: the package roles (its D1), the rename (D4), the cut
(D5), and which side owns which specs and tests (D8, D9). This change only
carries its framework deltas and graders across the cut. The deltas are the
ones the product commit `8555da9cd` removed from that change, as they stood
in its parent.

## Goals / Non-Goals

**Goals:** the framework's specs read as the split intended; each new
framework scenario has a daily test here.

**Non-Goals:** new checks or code; the product's half of any scenario.

## Decisions

### D1. Deltas are the product's, adapted only where this tree differs

Every MODIFIED and REMOVED header matches this tree's spec text exactly, as
the cut copied it. `platform/FR-014` and `FR-015` named the runtime library
`axonn_app`, `AxonnApp` and its copies `vendor/axonn_app` and
`vendor/axonn_gen` after the product's rename pass; the package here is
`lagrange_app` and `LagrangeGen.dependencies/0` vendors
`vendor/lagrange_app` and `vendor/lagrange_gen`, so the deltas say that.
`axonn_kit`, `AxonnKit` and the `axonn` hex organization stay: the first two
are the history the upgrade removes, the last is what the packages' `mix.exs`
name.

### D2. The graders read this tree, and know the product's apps by name

The product's graders found the framework through `lagrange.exs`; here they
read the repository root. This tree has no umbrella apps, so where a grader
asked "does a package depend on an app", it asks about the product's
applications by name (`:axonn`, `:axonn_web`, `:axonn_admin`,
`:reelsberry`) and about `in_umbrella`. `platform/FR-055/S2` asked that
no app migration touch a package's table; here it asks that no package's
migration create or alter a table another package's resource declares, the
half of the rule a package can break in this tree. `platform/FR-056/S2`'s product
half (a product module reads no package source by path) reads the product's
apps and stays a product test.

### D3. Scenarios the product grades are baselined here

`platform/FR-011/S4` reads the product's catalog (`Axonn.Design.Catalog`),
and `testing/FR-022/S4` to `S6` grade `Ops.ProductTests`, the product's test
check over its own apps. Their graders stay in the product; here they take
rows in `ops/baselines/unlinked_scenarios.baseline`.

### Reuse record

`Gatehouse.Graph.References` (module names a file defines and names, for
`platform/FR-067`), `ops/layers.exs` (roles), the product's eleven graders
(ported, not rewritten). No package code is touched.

## Risks / Trade-offs

- A grader holding the product's app names by list misses a product app
  added later → the list is the product's applications today, and a new one
  is a product change that would name it.
