## Context

See proposal.md, Why. `Preflight.extracted/3` runs `git archive ... ref openspec`.

## Goals / Non-Goals

**Goals:** a change that validates in a full checkout validates in the extract.
**Non-Goals:** following links outside the repository.

## Decisions

- **D1. Read the links from the tree, not the disk.** `git ls-tree -r ref openspec`
  lists mode-120000 entries; `git cat-file blob` gives each target. The target is
  joined to the link's directory and normalised; a path that leaves the repository
  root is dropped. The surviving targets are added to the `git archive` pathspec
  (repeated until no new link appears, bounded to 8 rounds). *Alternative:* archive
  the whole tree. Rejected: slow on a large repository.
- **D2. The first finding rides on the first line.** The refusal is
  "CHANGE fails openspec validate --strict: FIRST" followed by the remaining lines.
