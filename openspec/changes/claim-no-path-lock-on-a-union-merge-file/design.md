## Context

See proposal.md, Why. `Lagrange.Loop.BaseRule` already reads `git check-attr merge` to answer a conflict on a union file; the claim never asked.

## Decisions

- **D1. Read the attribute, not a list.** The claim asks git, so a product's own `.gitattributes` decides, and no setting repeats it. *Alternative:* the `append_only:` declaration of `verification/FR-1292`. Rejected: a product may set `merge=union` without declaring it, and the attribute is what makes the merge clean.
- **D2. One call, regular files only.** One `git check-attr -z merge -- <files>` for all named files in the root. A directory or a missing file is not asked and keeps its lock; a failed call keeps every lock. A path that is absolute or holds `..` is not asked.
- **D3. Only `union`.** A custom driver may stop a merge; `union` never does.
