## Context

After `keep-one-copy-of-the-tooling`, `gatehouse_openspec` holds axonn's
convergence grader. A second product wrote its own grader with the same
exit codes and three additions (see proposal.md, Why). This change covers
only those three additions, so that product can delete its copy.

## Decisions

- **Product keys are settings, not forks.** A product names
  `keys: [paper_trail: [:paper_trail]]`, the DSL section path of the key.
  One reader in the package grades every product key: `true` is graded by
  `Spark.extensions/1` holding an extension that defines the section, and
  any other value option by option through
  `Spark.Dsl.Extension.get_opt/3` and entity by entity through
  `get_entities/2` (`deps/spark/lib/spark/dsl/extension.ex:270,322`).
  Alternatives: a grader module per key, or every product's keys in the
  package vocabulary. A module per key repeats the same Spark read in each
  product; the vocabulary would make one product's extension a framework
  term (ADR 0012). Both are rejected.
- **The base-ref snapshot is the fallback, not a replacement.** A runner
  that takes `.baseline.json` keeps it. A gate has no runner, so it reads
  `git show <base>:<snapshot>`. Alternative: always snapshot at branch
  creation. That fails for a branch made by hand, so it is rejected.
- **The gate mode is a flag.** A product's `precommit` calls
  `--allow-remaining`, and its `prepush` does not. Alternative: map exit
  codes in each product's alias. The second product did that first, and it
  put the rule in two files, so it is rejected.
- **The snapshot is the `contract.md` sidecar.** `verification/FR-074`
  already fixes the layout: one `openspec/specs/<cap>/contract.md` per
  capability, written by the package's `mix openspec.ash.sync`. A product
  that runs the package's sync has that layout, so the base ref is read
  there and nothing else.
- **A coverage registry stays a product step.** A registry of coverage
  keys is one product's bookkeeping, not a contract key; it does not grade
  a resource's DSL. Cross-repository coverage rows are
  `prove-a-products-scenario-by-a-platform-test`.
- **No new mechanism for product process rules.** A punctuation ban and
  restricted paths already fit `Gatehouse.SourceRules` (`rules/0`, modules
  named in `.gatehouse.exs`).

## Reuse record

- The moved grader (axonn `openspec.ash.verify.ex`): its vocabulary, exit
  order (3 > 2 > 1) and `scope_creep_foreign`, all unchanged.
- `Gatehouse.OpenSpec.ObligationLock` and `Gatehouse.DocRules`: these
  already skip `ash-derived` regions (`doc_rules.ex:36`,
  `obligation_lock.ex:24`).
- `Gatehouse.OpenSpec.MutationRecorder` holds the `Fault-injection:` and
  `Caught-by:` pair the second product's own mutant check reads.
- `Gatehouse.SourceRules` holds product rules.
- The second product's grader was read for these three additions. None of
  its code is carried over.

## Risks / Trade-offs

- **The second product renders one file per domain today.** It moves to
  the sidecars when it replaces its sync with the package's; until then its
  base ref holds no sidecar and the grader falls back to `.baseline.json`
  or grades no creep.
- **A product key whose value is not in one section** cannot be graded by
  the generic reader. Such a key stays ungraded (exit 3) until it is.

## Enforcement

The grader is a mix task in `gatehouse_openspec`; `precommit` and
`prepush` run it as gate steps, and its exit code is the step's outcome
through `stop-the-gates-reporting-green`'s outcome type. A product key
is read only through the `keys:` setting, so a key with content and no
section cannot pass.

## Deferred

Cut by the owner's simplification review (2026-11-05).

- **A grader module per product key.** Replaced by the one Spark reader
  (Decisions). Build a module hook when a product key's value spans more
  than one DSL section, which no key in axonn or RESHER does.
- **The `snapshot:` setting** and `verification/FR-992/S2` (a per-domain
  snapshot path). `verification/FR-074` fixes the sidecar layout. Build the
  setting when a product must keep another layout and cannot run the
  package's sync.
