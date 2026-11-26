## Context

See proposal.md, Why. `Gatehouse.Bookkeeping.Attributes` already asks
`git check-attr -z merge` for the files a glob selects and reports those
whose value is not `bookkeeping`. `merge=union` is a built-in git driver
and needs no registration in a clone.

## Goals / Non-Goals

**Goals:** a generated product never hits a text conflict on a log whose
rows are only appended, and a missing attribute is a gate finding.

**Non-Goals:** drivers for other file kinds; row-level repair.

## Decisions

- **D1. Declare, do not infer.** `append_only:` in `.gatehouse.exs` is the
  single list. A docs sentence that says "append-only" is prose; the
  declaration is what the check reads. *Alternative:* grep the docs for the
  word. Rejected: it matches text, not intent.
- **D2. Reuse the check shape.** The new check lists tracked files with
  `git ls-files -z -- <globs>`, reads `git check-attr -z merge`, and
  reports each file whose value is not `union`. Same finding shape as
  `Bookkeeping.Attributes`, so output reads alike.
- **D3. Union only fits row appends.** `merge=union` keeps both sides'
  added lines. That is right for a log and wrong for an edited row, so the
  declaration is for files whose docs say rows are only added.
