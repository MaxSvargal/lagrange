Recommended: apply: the shipped principles template declares the numerals it owns, so a product numbers its own principles without reusing one (platform/FR-275).
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Declare the template's owned numerals

Task 3.1 of tasks.md. In `packages/gatehouse_openspec/priv/openspec/principles.md`,
replace the opening paragraph under `# Process Principles` (lines 3 to 7,
from "The process principles" to "live beside its own principles.") with
these three paragraphs, keeping the rest of the file:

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

Then run `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/principles_template_test.exs`;
the `platform/FR-215` tests stay green (the new text names only
`mix openspec.check`, which the test allows).

## Decision

Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: apply as recommended; the template text is in the patch `lgasks-1203-make-the-principles-template-product-neutral.patch`, which the orchestrator applies as a person commit, then runs the template test. Reason: a product can number its own principles without reusing a numeral the template owns (`platform/FR-275`).
