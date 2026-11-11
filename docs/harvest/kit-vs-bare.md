# Harvest of Axonn's kit-vs-bare A/B branch

Source: Axonn branch `claude/kit-vs-bare-ab-test-757e3b` at `eca8d6ddf`,
kept by the tag `keep/kit-vs-bare-ab-test` (it already existed, so no
new tag was made). The branch was read with `git show` and
`git ls-tree` only. Each of its 17 OpenSpec changes was read (proposal,
specs, tasks) and judged against Lagrange `lane/leftovers` at
`3cb84c43c`, its open changes and its archive.

## Verdicts

- **ALIVE**: the problem still exists in Lagrange; a draft change
  carries it.
- **ALREADY-DONE**: Lagrange has it; the evidence names where.
- **OBSOLETE**: the thing it fixes no longer exists.
- **PRODUCT**: the code it changes stayed in Axonn (the studio, the
  planner, the coder and verifier briefs, the design materializer and
  recorder, the batch harness). Lagrange has no counterpart, so nothing
  is harvested. Axonn `main` was not checked for whether these landed
  there; that is Axonn's own backlog.

A change with several requirements can carry several verdicts; the row
says which part goes where.

## Table

| Axonn change | Verdict | Evidence | Lagrange draft | Reasoning |
|---|---|---|---|---|
| `probe-foreign-row-owns-nothing` | ALIVE | `packages/lagrange_app/lib/lagrange_app/probe.ex`: `foreign_row/2` for the visitor scope with accounts falls back to the unscoped clause, which copies `user_id` and `sample_of`; `own_row/2` with accounts seeds no visitor row | `aim-the-probe-only-at-rows-beyond-its-reach` (`platform/FR-234`, `FR-235`) | S9 and S10 of the Axonn requirement map to the two gaps. Its S8 rename of the record input is not taken: Lagrange forms and the probe agree on `id`. |
| `saved-form-keeps-the-address` | ALIVE | `packages/lagrange_gen/lib/lagrange_gen/page_controller.ex`: `back_to/1` returns a bare path, and `Forms.hidden(:site)` sends `_page` without the query that `LagrangeGen.Lists` keeps search, sort and page in | `return-a-saved-form-to-its-whole-address` (`platform/FR-239`) | The live render already keeps the address; the plain one loses it. |
| `kit-runs-waste-less` | ALIVE (part) | FR-423 and FR-425: `LagrangeGen.Accounts.new_files/4` passes `claim.ex` and `roles.ex` through `absent/2`, and `gen.plan` never rewires accounts. FR-398: `probe.ex` `foreign_ids/3` has no readability check. FR-428: no members' pages exist. FR-416 is ALREADY-DONE: `deps/ash_phoenix/lib/ash_phoenix/types/decimal.ex` implements `Phoenix.HTML.Safe` for `Decimal`, and `LagrangeGen.Backend` adds `ash_phoenix` to every application with a database (`backend.ex:27`) | `rewire-accounts-when-the-plan-changes` (`platform/FR-237`, `FR-238`); `aim-the-probe-only-at-rows-beyond-its-reach` (`platform/FR-236`); `keep-members-pages-behind-sign-in` (`platform/FR-241`) | Split by the Lagrange module each part touches, so each draft is one coherent change. PRODUCT parts: the `#` link rule, the first-attempt wait, the undecided objection, migration naming, nullability and baseline (FR-399 to FR-401, Axonn proof code generation), FR-417, FR-426, FR-427 and `operators/FR-025`. |
| `fix-ab-run-failures` | ALIVE (part) | FR-403: the owner area (`lagrange_gen.gen.owner_area`, `Accounts.owner_area/2`) holds item pages only. FR-404: `LagrangeGen.Plan` pages carry no access marker. ALREADY-DONE: the sandbox credential (`packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex` `ensure/1`, and the `own_id` guarded undo in `provision.ex`), and the silent stage continuation (`packages/lagrange_engine/lib/lagrange/engine/stage_execution.ex:30`, `@silence_continuations 2`) | `give-the-owner-every-record-it-manages` (`platform/FR-242`); `keep-members-pages-behind-sign-in` (`platform/FR-240`) | The owner page is drafted as a generated LiveView like a record page (the screen draft was closed by `remove-the-record-screen`); `move-the-pages-out-of-the-platform` may move it into the products. PRODUCT parts: FR-403/S2 (fake actions in design scripts), the platform fault that spends no attempt, the slow checkout log, the variant retry, and the `1fr` and overflow checks of Axonn's recorder (`lagrange_browser` only counts grid columns). |
| `kit-coder-touches-less` | ALIVE (part) | FR-429: `LagrangeGen.Forms` writes no class on any part. FR-430: inputs are written by `Operations.entry/1`, again through `sent/1` in each clause, and again as `@inputs` in `LagrangeGen.OperationTest` | `write-each-generated-form-fact-in-one-place` (`platform/FR-243`, `FR-244`) | PRODUCT parts: FR-405 to FR-407 (the Coder's brief and method), FR-431 (the recipe notice), and FR-329/S3, whose skipped line moved because Axonn's `Confirmation.planned/2` appends lines; Lagrange's `LagrangeGen.Plan` (`plan.ex:383-405`) takes the line from the plan it encodes and nothing writes after it. |
| `kit-stays-off-the-design` | ALIVE (part) | FR-418: `LagrangeGen.Accounts.gated/4` rewrites `components/design/*.heex` forms and `who={@who}` into composed page templates, and `edits/2` inserts the account bar into any app layout | `keep-the-generator-off-templates-it-did-not-write` (`platform/FR-232`) | Rewritten as ownership by path and marker with notices, since Lagrange has no materializer to make the "same in both arms" comparison. PRODUCT parts: studio kit pages, the contract index, the platform-fault batch stop, the Verifier notes, and route precedence over materialized design pages. The kit's own sign-in page is already the generator's template (`auth_html`). |
| `build-loop-holds-the-contract` | ALIVE (part) | FR-384: no check compiles a `lagrange_gen` application with warnings as errors; `ops/lib/starter.ex` covers the kernel starter only, and the `lagrange_gen` suite compiles single modules | `compile-every-generated-app-without-warnings` (`platform/FR-233`) | The FR-384 rename of the record input is not taken (see the probe row). PRODUCT parts: FR-367 to FR-369 (Axonn's build loop). |
| `kit-costs-less` | ALREADY-DONE, OBSOLETE and PRODUCT | Notes and assignee traits: `packages/lagrange_gen/lib/lagrange_gen/traits.ex`. Navigation reach: `probe.ex` `navigation/1` reports pages not reached from `/`. The auth pages kept in the design wrapper are superseded by `kit-stays-off-the-design` | none | PRODUCT parts: the planner's structured data, the starting recipe, the fill-in list, and deterministic findings before the Verifier. |
| `design-and-scaffold-meet` | OBSOLETE | Superseded on the branch itself by `kit-stays-off-the-design`: FR-378, FR-379, FR-380 and FR-383 retired, FR-382 narrowed. Lagrange has no design form binder | none | Nothing left to fix once the generator stays off drawn templates. |
| `designed-update-buttons-bind` | OBSOLETE | The branch deleted the materializer binder (`materializer/bind.ex`); Lagrange never had one | none | |
| `kit-pages-land-after-the-build` | OBSOLETE | Kit pages are no longer designed (FR-419 on the branch); the `<template>` list is Axonn materializer code | none | |
| `batch-runs-without-a-browser` | PRODUCT | `mix axonn.batch` drives Axonn's studio. The `value=` attribute crash (design/FR-381) was in `axonn_kit/heex.ex`, the design form binder added by Axonn commit `a2983d6590`; Lagrange has no HEEx attribute reader (`lagrange_gen` reads tag names and fixed attributes by pattern only) | none | |
| `measure-the-kit-against-a-bare-coder` | PRODUCT | The batch arms and the grader live in Axonn's studio and harness | none | |
| `coder-starts-with-everything` | PRODUCT | The Coder's brief and workspace are Axonn's | none | |
| `page-answer-drops-nothing` | PRODUCT | The designer's page answer is Axonn's design pipeline | none | |
| `navigation-judged-by-reach` | PRODUCT | Axonn's Verifier judgement; the probe's reach check already exists in Lagrange (`probe.ex` `navigation/1`) | none | |
| `page-styles-reach-every-page` | PRODUCT | The materialized head and stylesheet are Axonn's materializer | none | |

## New drafts

All are `status: draft` in the `platform` capability, one commit each on
`lane/kit-harvest`. Requirement ids were taken in order from
`mix gatehouse.openspec.id_next platform` (next free was `FR-221`) and
checked against every local branch of the Lagrange repository.

| Draft | Requirements |
|---|---|
| `aim-the-probe-only-at-rows-beyond-its-reach` | `platform/FR-234`, `FR-235`, `FR-236` |
| `rewire-accounts-when-the-plan-changes` | `platform/FR-237`, `FR-238` |
| `return-a-saved-form-to-its-whole-address` | `platform/FR-239` |
| `keep-members-pages-behind-sign-in` | `platform/FR-240`, `FR-241` |
| `give-the-owner-every-record-it-manages` | `platform/FR-242` |
| `write-each-generated-form-fact-in-one-place` | `platform/FR-243`, `FR-244` |
| `keep-the-generator-off-templates-it-did-not-write` | `platform/FR-232` |
| `compile-every-generated-app-without-warnings` | `platform/FR-233` |

Product-facing drafts (members' pages, the owner page, the generator
leaving drawn templates alone) change what a generated application does
for a person; approving them is the owner's call.
