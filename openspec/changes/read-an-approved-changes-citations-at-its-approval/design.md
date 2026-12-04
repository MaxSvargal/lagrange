## Context

`Citations.findings/2` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/citations.ex:21`) resolves `path:line` in the current tree. A `repo@sha:path:line` citation is not resolved (`packages/gatehouse_openspec/lib/gatehouse/open_spec/citations.ex:18`).

## Evidence

MEASURED 2026-11-25 on 130.17.17.61, read only.

- train23-1124 (`/home/dev2/orch/train23-1124.out`, formed 19:22Z, red 21:05Z) failed on two findings, `proposal.md` and `design.md` of `start-every-child-mix-of-the-gates-from-one-environment`: `lagrange@8849aaa1e:packages/gatehouse/lib/gatehouse/seat.ex:233`: no file. Cause: `lane/lggq-1124` commit 2fc0ae5c3 moved the file; the cited change was approved on main in 8849aaa1e (`git log --oneline` of `origin/main`), after the lane forked. `~/lanes/t23fix-1125.md:3` to `:12`: "the lane forked from 8712d72ee ... alone it was green", and the fix commit f444edc5f kept the file at its old path.
- `~/lanes/t31fix-1125.md:27`: "178 gate 1: red, only proposal_checks: draft ship-the-invariants-kit-with-the-test-kit cited line 89 of `laws.ex`, two files after derive2". Two gates instead of one for the lane.
- Nothing of this class in the other train logs of 2026-11-23 to 2026-11-25.

## Decisions

### D1. The approval commit

It is the commit that set the change's `status:` to `approved` (the first commit, on the first parent of the tip, whose tree holds `status: approved` for the change; it carries `Approved-By:`). The lookup runs only for a change with a citation that the current tree does not resolve, so a tree without such a change reads no history. Where no such commit exists, the citation fails as today.

### D2. The tree at the approval

`git ls-tree` and `git cat-file` at that commit answer the same questions as the current tree: the file as written, or the one basename, and the line count. A citation that resolves there is printed as a warning: path, line, the approval sha, and the tree commit that no longer holds it.

### D3. Pinning drafts

`--pin` reads each citation of the draft that the current tree resolves and writes `lagrange@<sha>:path:line`, `<sha>` the short revision of HEAD. It is refused for an approved change and for a tree with uncommitted changes to the cited file. `lagrange` is the repository name of `verification/FR-1018`'s form; another repository is configured by `openspec: [name:]`. Pinning is for a file that a lane moves or shortens; nothing pins on its own.

## Risks / Trade-offs

- [An approved change whose citation no longer resolves hides a real defect of the text] -> the finding stays as a warning and the loop's task that reads it still sees it in the changed file list.
- [Cost of `git log` for the fallback] -> D1, only for a change with an unresolved citation.
