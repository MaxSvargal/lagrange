## Context

The mirror at `/srv/git/lagrange.git` takes a branch per draft, lane, land and loop run, and nothing leaves it. A branch's changes are copies of directories that `main` later received, usually through a landing train that merged the branch itself. The remaining refs are records, not work.

## Evidence

MEASURED 2026-11-24 on 130.17.17.61 as dev2, on `origin/main` 526adf831, by `git branch -r --no-merged origin/main`, `git diff --name-only origin/main...BRANCH -- openspec/changes` and the listings of `openspec/changes/` (552 names) and `openspec/changes/archive/` (302 names); script `/tmp/autom-scripts/classify.py`:

- 380 remote branches are not merged into `main`.
- Of the 208 branches under `draft/`, `lane/`, `land/`, `loop/`, `fix/`, `hotfix/`, `person/`, `pin/`, `claude/` and `green`, 116 are unmerged and touch a path under `openspec/changes/`. 91 of those 116 carry only change names that `main` holds (in `changes/` or `archive/`), and 25 carry at least one name `main` lacks.
- By family: `draft/` 18 held and 4 carrying; `lane/` 28 and 15; `land/` 16 and 6; `loop/` 25 and 0.
- The 18 draft branches the owner's triage called settled are `draft/agent-economy`, `draft/answer-defects-1122`, `draft/checks-speed-1121`, `draft/converge-fleet-file-1122`, `draft/effective-cores-1122`, `draft/lane-gate-cancel-1122`, `draft/lessons-1122`, `draft/park-ceiling-evidence-1122`, `draft/platform-efficiency-1123`, `draft/record-the-verdict-of-a-routed-gate-run`, `draft/route-178-1123`, `draft/scale-test-waits-by-the-host-load`, `draft/seat-test-databases-1122`, `draft/slot-branch-1123`, `draft/stability`, `draft/sweeps-1123`, `draft/warm-mix-node-1122` and `draft/workstation-heavy-runs-to-check-host` by name match alone. This count reads names only: it does not check the state `main` holds them in or the non-openspec paths, which is what FR-828 adds, so the sweep's own `settled` count may be lower.
- The mirror already uses the move: seven refs sit under `archive/` (`archive/lane/steward-train`, `archive/land/1119e` and five more) and seventeen under `backup/`.

Searched for a covering change: `git grep` over `origin/main` `openspec/changes` and the 116 branches above for `branches`, `archive/`, `unmerged` and `sweep`; the only match is `show-branch-drift-against-main` (`coding-loop/FR-401`).

## Goals / Non-Goals

**Goals:** a branch list the orchestrator can read in one screen, and a safe move for the settled ones.

**Non-Goals:** deleting; judging code branches.

## Decisions

### D1. The state of a change on main

For each directory `C` under `openspec/changes/` a branch adds or modifies (`git diff --name-only --no-renames origin/main...BRANCH -- openspec/changes`, first path component after `changes/`, `archive/` excluded): `archived` when `archive/INDEX.tsv` on `main` has a row for `C` or a directory `archive/<date>-C` exists; else the `status:` of `main`'s `openspec/changes/C/.openspec.yaml`; else `absent`. `approved` and `archived` hold the change; an approved change cannot be edited (`CLAUDE.md`, "Specs change only by archiving"), so a branch's copy of it is superseded whatever it says.

### D2. Settled

At least one change, all held, and `git diff --name-only origin/main...BRANCH` lists only paths under `openspec/`. A branch with no change, or any code path, is never settled: its commits may be the only copy of work.

### D3. The move

For a settled branch `B` at tip `T`: `git push REMOTE T:refs/heads/archive/B` (no force; an existing ref at another tip refuses and the branch stays); `git ls-remote REMOTE refs/heads/archive/B` must read `T`; then `git push --force-with-lease=refs/heads/B:T REMOTE :refs/heads/B`. The lease makes a branch that moved since the listing stay. A failure after the first push leaves both names on the same tip, which a rerun completes.

Rejected: `git branch -m` on the mirror (a server-side rename the lease cannot guard), and deleting without the archive ref (loses the tip).

### D4. What never moves

`main`, `green`, any ref under `archive/` or `backup/`, a branch whose tip is younger than a day (`--min-age`, default 24h), and a branch holding a change that has a live claim ref `refs/claims/CHANGE` on the remote (`claim-a-change-for-a-named-branch`). Each is printed with its reason.

## Risks / Trade-offs

- A person's tooling that names an old branch loses the name. The archive name is printed with each move and the report is the record.
- The remote's pre-receive policy may refuse a deleting push; then the branch keeps both names and the report says `archive ref pushed, old name kept: REASON`.
