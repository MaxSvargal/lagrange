## Decisions

- **D1. One keyed ceiling file, not one per package.** The bookkeeping kind
  `keyed` merges it by row, as it does `complexity.ceiling`. A per-package
  file would be a seam nobody else shares.
- **D2. A new package starts at zero.** A package without a row is held at
  zero, so the first such call in it is a decision.

### Enforcement

The source rule, in `mix precommit`.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Gatehouse.SourceRules` | reused: the rule's host |
| `ops/baselines/*.ceiling` and the keyed bookkeeping | reused: the row format and its merge |
| `Gatehouse.Ceilings` | rejected: it reads `docs/agents/ceilings`; a raise here needs a person through the existing rule for `ops/baselines` |
