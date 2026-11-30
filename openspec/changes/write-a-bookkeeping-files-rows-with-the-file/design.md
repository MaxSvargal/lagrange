## Context

`Gatehouse.Bookkeeping.Attributes` (`packages/gatehouse/lib/gatehouse/bookkeeping/attributes.ex:31`) reads `git check-attr merge` for each file the `kinds:` globs select and lists those without the driver. `Gatehouse.Bookkeeping.Debt` lists ratchet files without an entry (`packages/gatehouse/lib/gatehouse/bookkeeping/debt.ex:57`). Both know the file, the glob and the line to write; neither writes.

## Evidence

MEASURED 2026-11-25 on 130.17.17.61, read only. `train33-1125-check.log` (`/home/dev2/orch`): `bookkeeping.attributes` names `packages/lagrange_kernel/test/access.matrix` and `packages/lagrange_kernel/test/derived.lock`, `bookkeeping.debt` names `derived.lock`. The commit that added both files, 96f309ace (`git log --all -- packages/lagrange_kernel/test/derived.lock` in `lagrange-base`, 2026-11-25 07:39 +0300, `origin/lane/derive1-1125`), edited `./.gatehouse.exs` to add `**/derived.lock` to `kinds: register:` and `**/access.matrix` to `kinds: lock:`, and the `ratchets:` row `{["**/*.ceiling", "ops/baselines/*", "openspec/specs/obligations.lock", "**/access.matrix"], ...}`, but no line for `derived.lock` and no `.gitattributes` line. So the lane wrote two of the four rows it needed.

Other findings of the same class in the train logs: none in the 28 logs of 2026-11-23 to 2026-11-25. The class costs one train, 2.2 flight hours, with 15 lanes held.

## Decisions

### D1. Writing the attribute line

The line is the one the check prints (`Attributes.lines/1` shape), appended after the last `merge=bookkeeping` line of `.gitattributes`, so `git check-attr` reads it in this clone at once. The merge driver is registered by `mix setup` as today; the command says so when the clone has no driver.

### D2. The ratchets entry

The entry is appended to the `ratchets:` list with the owner of the `Change:` trailer of the commit that added the file, and `ratchet: :down`. A file added by a commit without that trailer is refused, naming the line to add. The edit uses the parsed `.gatehouse.exs` and is refused when the list is not a literal list of `{[globs], opts}` tuples, naming the line.

### D3. Where it runs

In `mix gatehouse.fix` as the fix of the two steps, so the gates and the cheap hand-back both offer it, and by hand.

## Risks / Trade-offs

- [A tool edits `./.gatehouse.exs`] -> the entry is appended at the end of one list, the file is formatted by `mix format`, and a second run changes nothing.
- [`verification/FR-1320` supersedes it] -> its first task deletes this command with the check.
