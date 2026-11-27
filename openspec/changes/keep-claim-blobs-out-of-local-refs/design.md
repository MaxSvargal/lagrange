## Context

`Gatehouse.Preflight` runs a list of checks side by side before a gate's
first step; a gap is an `environment:` line naming the input and its repair
command, and no step runs (`packages/gatehouse/lib/gatehouse/preflight.ex:81`).
A claim is written as a blob and pushed by `IdClaims.claim/5`, listed and read
by `IdClaims.infos/3` and `IdClaims.info/4`
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex:40`).

## Decisions

### D1. A check in the preflight, not a new command

Options: (a) a `mix gatehouse.doctor` task; (b) a `Gatehouse.Preflight`
check. Choice (b): the preflight already runs before every gate run in a lane
or loop checkout, prints the repair command beside the input, and is the place
a session reads when a gate says `environment:`. A new task nobody runs finds
nothing. The cost is that a stray ref blocks every gate run until it is
removed; that is the point, because git's gc fails on it during a commit
(`## Evidence`).

### D2. Which refs

A ref is stray when it lies under `refs/heads/` or `refs/remotes/` and its
object is a blob or a tree, or lies under `refs/claims/` or `refs/ids/` at
all (those namespaces live on the mirror only). A tag may point at a blob
legitimately, so `refs/tags/` is not read. One `git for-each-ref` with
`%(objecttype)` reads every ref once.

### D3. The repair command

The gap names `git for-each-ref --format='delete %(refname)' <prefixes> |
git update-ref --stdin`, with only the stray refs' prefixes. Each deletion is
safe: the claim stays on the mirror, and a stray branch ref to a blob is not
a branch. The check prints, the person runs.

### D4. The no-fetch rule is a source rule

The rule needs to hold in code, skills and docs, not only in people. A source
rule over `packages/lagrange_loop/lib`, `packages/gatehouse_openspec/lib` and
the skills under `packages/gatehouse_openspec/priv/claude_plugin/skills` fails
on a `fetch` or `+refs/claims/` or `refs/ids/` refspec with a destination.
`git fetch REMOTE SHA` with no destination stores no ref and stays allowed; so
do `ls-remote` and `cat-file`.

## Risks

- A product that keeps a ref to a blob on purpose in `refs/heads` or
  `refs/remotes`: `preflight: [refs: false]` skips the check.
- A clone with 177 stray refs fails every gate run at once: the gap line lists
  the first three and the count, and the one command clears all of them.

## Evidence

Read on 2026-11-26 from the report of lane `gapfix2-1125` and its transcripts
(session notes under `~/orch/gapfix2-1125.md`, not in the tree):

- At 19:39 on 2026-11-25 a chat session ran
  `git fetch +refs/claims/*:refs/remotes/claims/*` in `~/loops/lagrange` and
  left 177 refs `refs/remotes/claims/*`, each pointing at a claim blob.
- At 21:06 a second session ran `git fetch -q origin
  refs/claims/<c>:refs/remotes/claims/<c>` for two changes in the warm checkout
  `warm-node-1122`.
- An accept's `git commit` there ran `gc --auto` (5975 loose objects, near the
  threshold). gc runs `git reflog expire --all`, which parses each ref with a
  reflog as a commit, and printed `error: object 635366e7... is a blob, not a
  commit`. Reproduced in a scratch repository: `git update-ref
  refs/remotes/claims/c BLOB` then `git gc` prints exactly that line;
  `rev-list --all`, `for-each-ref --contains`, `branch --contains`,
  `commit-graph write` and `pack-refs` do not.
- No code fetches into `refs/remotes/claims`: `lagrange@61469e52a:packages/lagrange_loop/lib/lagrange/loop/claims.ex:23`
  lists claims and `lagrange@61469e52a:packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex:98`
  reads one by name. `lagrange@61469e52a:packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:212`
  runs `for-each-ref --contains SHA refs/remotes`, which tolerates blobs.
- The orchestrator deleted the refs by hand on 2026-11-26 with
  `git for-each-ref --format='delete %(refname)' refs/remotes/claims | git update-ref --stdin`;
  `git reflog expire --all --dry-run` then printed nothing.
