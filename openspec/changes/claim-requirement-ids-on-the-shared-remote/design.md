## Context

`Gatehouse.OpenSpec.IdReservations` keeps `ids.tsv` under one clone's
common git dir. Lanes on the Mac, on the server loop and in other Mac
clones are different clones, so their files are disjoint. Every clone
does share a remote: the dev-server mirror (`server`,
`/srv/git/lagrange.git`) that loops push lane branches to.

## Decisions

### D1. One ref per claimed id on the shared remote

`id_next` writes a small blob (branch, host, worktree, time), then
pushes it, without force, to `refs/ids/CAP/FR-N` on the remote. A ref
outside `refs/heads` and `refs/tags` is never overwritten by a push
without force, and each claimant's blob differs, so exactly one push per
id succeeds. The loser takes the next number and tries again, up to the
count asked. The blob must differ per claimant: pushing one commit sha
twice is a no-op that succeeds for both.

Order inside a call: lock `ids.tsv` (FR-1105), list the remote's
`refs/ids/*` with `ls-remote`, compute candidates past declared, local
and remote claims, claim each by push, record the winners in `ids.tsv`.
The remote is the arbiter; the file is a cache that lets `--peek` and an
offline call work.

### D2. Ending a claim

A call deletes `refs/ids/CAP/FR-N` (a push of the empty source) when the
id is declared on the base branch, and when its claimant's branch is
absent from the remote and the blob is older than 7 days. Both are best
effort; a stale ref only leaves a gap, which monotonic ids already
allow.

### D3. Offline degrades, never blocks

No remote configured, or a push or `ls-remote` that fails within 10 s:
`id_next` prints the ids from the local file as FR-1105 does, warns on
stderr `claims not shared: REMOTE unreachable`, and exits 0. The
`unreserved ids` check (D5) then treats an unreachable remote as
advisory.

### D4. `--claim ID...` for ids chosen by hand

Runs D1 for the ids given. A taken id fails with the holder's branch
and host and the next free id. Free ids are claimed and recorded.

### D5. A precommit check for unclaimed new ids

`Gatehouse.OpenSpec.UnreservedIds`: the ids the branch adds under
`openspec/changes/*/specs/**` headings, against the base ref, are each
looked up in `ids.tsv` and in the remote's `refs/ids/*`. An id with no
row for this branch and no ref is a finding: `CAP/FR-N is declared and
not reserved; run: mix gatehouse.openspec.id_next --claim CAP/FR-N`. An
id held by another branch's claim is a finding that names the holder and
the next free id. Ids that exist on the base are skipped. Unreachable
remote: advisory.

### D6. The prompt text lives in the lane protocol

All role prompts end `Follow lagrange-lane-protocol` and the runner
loads that skill for every role, so one new section there reaches the
lane, implementer, planner and loop agent. No prompt struct field
changes.

## Alternatives weighed

| Alternative | Verdict |
|---|---|
| Ref per id on the shared remote (chosen) | Atomic, no new service, works from every clone that reaches the mirror; a few refs to prune |
| Reservation file on the loop host, over ssh | Needs host access and a lock over ssh; Mac offline breaks it; a custom protocol |
| A reservations file committed to `main` | Touches the tree and the gates, races with every push, needs a commit per id |
| HTTP or Ash endpoint on the loop host | A new service during the hardening pause |
| Detection only at merge (today, plus a check) | Cheap, but the collision is found after both lanes did the work; kept as the backstop |
| Disjoint number ranges per clone | No coordination, but ids stop being dense and the ranges need an owner |

## Reuse record

- `IdReservations` (lock, cache, pruning) and `IdNext.next/4`: kept; the
  remote claim is one more input and one more step in `reserve/3`.
- `Gatehouse.Base.ref/1`: the base lookup.
- `Ids` (`verification/FR-070`): kept as the backstop.
- Considered: `git notes` on `main` (rejected: written by commits).

## Enforcement

`FR-1158` to `FR-1160` scenarios in `gatehouse_openspec`'s suite, over
fixture repositories with a bare remote and two clones.

## Risks / Trade-offs

- **A new kind of ref on the mirror.** The default is the dev-server
  mirror only (standing permission 6 covers the mirrors); the GitHub
  remote is never the default. A person can point the setting elsewhere.
- **A mirror that rejects non-branch refs** makes every call degrade to
  D3; task 1.1 proves the push on a bare repository first.
- **Abandoned claims** leave gaps; D2 prunes them.

## Open Questions

None.
