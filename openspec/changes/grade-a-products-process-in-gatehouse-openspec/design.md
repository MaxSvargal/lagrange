## Context

After `keep-one-copy-of-the-tooling`, `gatehouse_openspec` holds axonn's
convergence grader. RESHER wrote its own grader with the same exit codes
and three additions. This change covers only those three additions, so that
RESHER can delete its copy.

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
- **The gate mode is a flag.** RESHER's `precommit` calls
  `--allow-remaining`, and its `prepush` does not. Alternative: map exit
  codes in each product's alias. RESHER did that first, and it put the
  rule in two files, so it is rejected.
- **No new mechanism for product process rules.** The dash ban and the
  restricted paths already fit `Gatehouse.SourceRules` (`rules/0`, modules
  named in `.gatehouse.exs`).

## Reuse record

- The moved grader (axonn `openspec.ash.verify.ex`): its vocabulary, exit
  order (3 > 2 > 1) and `scope_creep_foreign`, all unchanged.
- `Gatehouse.OpenSpec.ObligationLock` and `Gatehouse.DocRules`: these
  already skip `ash-derived` regions (`doc_rules.ex:33`,
  `obligation_lock.ex:23`).
- `Gatehouse.OpenSpec.MutationRecorder` holds the `Fault-injection:` and
  `Caught-by:` pair that RESHER's `tools/gates/mutants.ex` checks.
- `Gatehouse.SourceRules` holds product rules.
- RESHER's `ResherGates.ContractVerify` was read for these three additions.
  None of its code is carried over.

## Risks / Trade-offs

- **Two snapshot layouts.** axonn renders into `contract.md` sidecars, and
  RESHER renders into `openspec/specs/_ash/*.md`. The fallback needs one
  path setting. Mitigation: make the path a setting until the owner picks a
  layout.
- **Product key modules call Ash introspection.** They run in the product's
  `dev` env, as the grader does.

## Open Questions

- Which snapshot layout is canonical: the `contract.md` sidecar per
  capability, or one `_ash/<domain>.md` per domain?
- Should RESHER's coverage registry keys (`docs/coverage/registry.csv`) be a
  product key, or stay a separate product step?
