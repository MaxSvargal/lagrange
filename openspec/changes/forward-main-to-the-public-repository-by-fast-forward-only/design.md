## Context

The mirror on the loop host is where lanes, trains and the loop push, and
where `main` lands. Its `post-receive` hook forwards heads to the row's
forward URL in the background
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:39`),
holding `main` back while `green` names another commit (line 34). The
push refspec is `'+refs/heads/*:refs/heads/*'` (line 53): a forced update
of every head, `main` included. People also push to GitHub directly, from
the owner's Mac and from server 217, so GitHub's `main` moves on its own.

## Evidence

MEASURED 2026-11-26 on 130.17.17.61 as dev1, in a worktree of
`/srv/git/lagrange.git`, read only:

- `git merge-base 52a94f57d origin/main` prints
  `c75688f9c4553312ad9ca5295b21b5b0ecaa314b`, committed
  2026-11-22 18:09:47 +0700 ("Baseline the proof probe fixture's stages").
- `git rev-list --count c75688f9c..52a94f57d` prints 408 (GitHub only).
- `git rev-list --count c75688f9c..origin/main` prints 598 (mirror only).
- The forward refspec with `+` on every head:
  `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:53`.
- `forward-each-mirror-as-declared` has 0 of 11 tasks ticked; its key
  install is a person step (task 5.1), so no forward runs today and the
  force has not fired yet.
- The lane `lgmerge-1126` merges the two histories by hand (the brief of
  this lane, 2026-11-26).

The orchestrator's brief names the same shape for RESHER: GitHub
`vetin-pilot/RESHER_2027_2` and the mirror `/srv/git/resher.git`.

## Decisions

### D1 Fast-forward only for `main` and `green`

The hook's refspec becomes `+refs/heads/*:refs/heads/*` with
`^refs/heads/main` and `^refs/heads/green` excluded, plus
`refs/heads/main:refs/heads/main` and `refs/heads/green:refs/heads/green`
without `+` (`main` still held back by `deployment/FR-443`). Git refuses a
non-fast-forward of those two on the remote; the hook reads the porcelain
line, writes `refs/heads/main<TAB>PUBLIC<TAB>refused: public moved<TAB>TIME`
to `forward.state` and the file `forward-diverged` (`PUBLIC<TAB>MIRROR`),
and still exits 0. Alternative: `--force-with-lease` on the last forwarded
sha. Rejected: a lease still overwrites when the lease matches a stale
read, and nothing should ever overwrite the public `main`.

### D2 The watch brings public commits in through a train branch

The approved `coding-loop/FR-595` has the watch fetch the mirror and keep
one `base_ahead` item per local head (not built yet). This change adds a read-only fetch of the
public `main` into `refs/public/main` of its checkout, for each row with
a forward URL. Public commits the mirror lacks open one item
`public-ahead:REPO` and push `train/public-SHA12` (the public head) to the
mirror once; `coding-loop/FR-599` turns that into a train entry, so the
merge is gated like any lane. Alternative: merge on the mirror in the
hook. Rejected: a merge without gates is how the trunk broke before.

### D3 One rule per row

The rule is in the role's template, so every row with a forward URL,
RESHER's included, gets it at the next converge.

## Risks / Trade-offs

- A public push that conflicts with the mirror's `main` holds its train
  entry for a person, and the item stays open until then; that is the
  intent.
- A failed public fetch (GitHub down) is a skipped check for the tick,
  recorded, not an item.
