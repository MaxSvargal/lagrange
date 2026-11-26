## Context

`Gatehouse.SourceRules.TestIntegrity` measures the diff against the base. Per test file it counts removed and added assertion lines, takes out lines moved between test files, and judges the rest: a file that loses more than it gains is weakened, and a changed test file with no implementation change is a rewrite.

## Evidence

MEASURED 2026-11-24 on 130.17.17.61, as dev2, on lane/kitfin-1125 (Lagrange main 61469e52a): with `packages/lagrange_resource/test/support/lagrange/resource/test/isolation.ex` and `transitions.ex` moved to `packages/lagrange_resource/test_kit/lagrange/test_kit/`, `mix gatehouse.openspec.task_commit` refused an unrelated commit with:

    test_integrity:
      packages/lagrange_resource/test/support/lagrange/resource/test/isolation.ex: 1 assertion lines removed and 0 added against the base; restore them, or have a person commit the rewrite
      packages/lagrange_resource/test/support/lagrange/resource/test/transitions.ex: 1 assertion lines removed and 0 added against the base; restore them, or have a person commit the rewrite

Commit 72b68f5ae (2026-11-22, task 4.1 of `give-the-test-kits-engine-and-hosting-builders`) records the same refusal.

## Decisions

### D1. Kits are targets of a move, never subjects

The guard reads `integrity: [kits: globs]`. Changed files matching it join the counted lines with their added assertion lines only, and are left out of the weakened and rewrite judgements. The existing move rule then takes a support file's removed line out when a kit adds it.

- Rejected: kits in the `tests:` globs. Every hygiene rule reads them, and kits are excluded from the source rules on purpose.
- Rejected: judging kits as tests. A kit change would then need an implementation change beside it, which a kit is.

### D2. The setting is the product's

The default is no kits, as for `code:`, so a product without test kits sees no change. Lagrange names `packages/*/test_kit/**/*.ex`, the home `testing/FR-928` gives a package's test code.

## Risks / Trade-offs

- [An agent moves an assertion from a test into a kit it never calls] -> the assertion still runs only if a test uses the kit; the move is visible in the diff, and the kit's own scenario tests cover the kit.
