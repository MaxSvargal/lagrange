## 1. Seed

- [ ] 1.1 Add the pure `Gatehouse.Graph.Ranks.seed/2`: within each layer, the missing layer included, condense the unranked contexts' cycles, rank each one above the highest rank it names, keep every hand rank, and return the ranks with the edges `Contexts.upward/2` still flags; verify `verification/FR-997/S1`, `S2` and `S3` at the function; oracle: ranking per layer with `nil` layers skipped leaves S1's `Sales` and `Catalog`, which have no layer, unranked.

## 2. Exemption

- [ ] 2.1 Read a `rank` mark in the fourth column of a baseline row, pass the marked edges from `Gatehouse.Graph.config/1`, skip them in the rank check, and write the mark back in `Gatehouse.Graph.Baseline.write/2` so `--write-baseline` keeps it; verify `verification/FR-997/S2` through `mix gatehouse.graph --check`, then again after `--write-baseline`; oracle: today's `write/2`, which prints three columns, drops the mark and S2's second `--check` fails on `rank`.

## 3. Flag

- [ ] 3.1 Add `--seed-ranks` to `mix gatehouse.graph`: write each seeded rank into the contexts file through `Code.string_to_quoted_with_comments/2` and `Code.quoted_to_algebra/2`, write each breaking edge marked into the baseline, and with no baseline create one beside the contexts file and add `baseline:` to `.gatehouse.exs`; verify `verification/FR-997/S1`, `S2` and `S3` end to end over fixture projects, and that a header comment in the contexts file survives; oracle: writing the file with `inspect/2` loses the header comment.
- [ ] 3.2 (attended) Run `mix gatehouse.graph --seed-ranks` in axonn and reelsberry and commit the result in each; verify `mix gatehouse.graph --check` passes in both; oracle: seeding axonn's `:l3` contexts as one SCC gives all 7 one rank and marks every one of its 24 baseline edges.

## 4. Install

- [ ] 4.1 On a fresh project, make `mix gatehouse.install` write `graph:` with `root: "lib/<app>"`, the namespace and `contexts: "contexts.exs"`, a `contexts.exs` with one context per directory under the root, seeded by 1.1, each context's `exports:` holding the modules other contexts name, and `:graph` in the `precommit` list; verify `verification/FR-998/S1`; oracle: writing the contexts with `exports: []` fails S1's `--check` on the export rule.

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `openspec validate seed-a-products-context-ranks --strict`.
