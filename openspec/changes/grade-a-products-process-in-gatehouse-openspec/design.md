## Context

After `keep-one-copy-of-the-tooling`, `gatehouse_openspec` holds axonn's
convergence grader. A second product wrote its own grader with the same
exit codes and three additions (see proposal.md, Why). This change covers
only those three additions, so that product can delete its copy.

## Decisions

- **Product keys are settings, not forks.** A product names
  `keys: [paper_trail: Mod]`. `Mod` reads the DSL value for one resource.
  Alternative: put every product's keys into the package vocabulary. That
  would make one product's extension a framework term (ADR 0012), so it is
  rejected.
- **The base-ref snapshot is the fallback, not a replacement.** A runner
  that takes `.baseline.json` keeps it. A gate has no runner, so it reads
  `git show <base>:<snapshot>`. Alternative: always snapshot at branch
  creation. That fails for a branch made by hand, so it is rejected.
- **The gate mode is a flag.** A product's `precommit` calls
  `--allow-remaining`, and its `prepush` does not. Alternative: map exit
  codes in each product's alias. The second product did that first, and it
  put the rule in two files, so it is rejected.
- **The snapshot path is a setting.** `snapshot:` names where the derived
  snapshot lives, defaulting to the moved grader's `contract.md` sidecar.
  Alternative: pick one layout now. Both layouts are in use and neither
  product's gate needs the other gone, so the choice is left to the owner
  without blocking this change.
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
  already skip `ash-derived` regions (`doc_rules.ex:33`,
  `obligation_lock.ex:23`).
- `Gatehouse.OpenSpec.MutationRecorder` holds the `Fault-injection:` and
  `Caught-by:` pair the second product's own mutant check reads.
- `Gatehouse.SourceRules` holds product rules.
- The second product's grader was read for these three additions. None of
  its code is carried over.

## Risks / Trade-offs

- **Two snapshot layouts.** axonn renders into `contract.md` sidecars, and
  the second product renders one file per domain. Mitigation: the
  `snapshot:` setting (`verification/FR-992/S2`).
- **Product key modules call Ash introspection.** They run in the product's
  `dev` env, as the grader does.

## Enforcement

The grader is a mix task in `gatehouse_openspec`; `precommit` and
`prepush` run it as gate steps, and its exit code is the step's outcome
through `stop-the-gates-reporting-green`'s outcome type. A product key
module is called only through the `keys:` setting, so a key with content
and no module cannot pass.

## Open Questions

- Which snapshot layout is canonical: the `contract.md` sidecar per
  capability, or one file per domain? Deferrable: `snapshot:` reads either.
