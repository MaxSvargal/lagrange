# SCR-001: a sweep cannot remove files another loop account owns and leaves a half-deleted tree

Status: accepted

Recommended: remove another loop account's files by running the removal as that account through `lagrange-as`, and report what stays instead of leaving a partial tree.

## Trigger

Signature: contradiction
Criterion: coding-loop/FR-352, coding-loop/FR-353, deployment/FR-357, design D4
Iterations affected: none yet (found by a manual cleanup on the loop host before the first task)
Cost to date on this criterion: $0.00

## Current text

> `mix lagrange.loop gc` SHALL remove each clean worktree on a `plan/` or
> `loop/` branch that the base branch holds and that no live run uses,
> whether or not the loop store records it, and SHALL delete that branch.

> gc SHALL remove a worktree of no live run whose last change is older
> than `loop: [worktree_ttl_days:]` (default 3) after it has written the
> worktree's uncommitted changes as a commit on `refs/loop-attic/<branch>`,
> and SHALL keep the branch.

> The `loop_host` role SHALL remove the loop's and the gates' temporary
> directories older than 1 day, SHALL run each loop account's `gc` and its
> worktree age rule (`coding-loop/FR-353`) and prune its container build
> cache and unused images older than 2 days once a day

> Both go through `git worktree remove --force` and then `rm -rf` for the
> unregistered ones. (design D4)

## Why the loop cannot satisfy it

MEASURED 2026-11-13 on the loop host:

- `git worktree remove` of `worktrees/lagrange/ed4465d9` failed with
  "Permission denied" on files owned by root and by the dev2 account
  under `packages/lagrange_host/priv/ansible/.collections`, and left a
  half-deleted tree: the worktree was neither whole nor gone.
- 6 dev2-owned `/tmp/gl-*` directories survived a sweep run by dev1.
- The container build cache grew about 6G per account between prunes.

The requirements say "SHALL remove" but name no account to remove as.
A gc that runs as one loop account cannot unlink files another account
or root wrote into a shared worktree or `/tmp`, so the literal text
cannot hold on a host with more than one loop account. The two ways an
implementer would close the gap are both wrong: `sudo rm` breaks
`deployment/FR-076` ("the host scripts ... SHALL switch accounts only
through it", meaning `lagrange-as`) and the pool sudoers, which grants
the owner only `sudo -n lagrange-as` as pool users; and continuing past
the error is what produced the half-deleted tree, which `git worktree
list` still shows and the next gc trips over again. The text also says
nothing about what the run reports when a removal stays partial, so the
leak is silent and the ceiling target cannot be graded.

## Fault layer

Spec

The requirements fix what is removed and when, but not as whom, nor the
state a failed removal leaves. That gap is in the approved requirement
text and design D4, not in code or tasks: an implementation that follows
D4 literally reproduces the measured failure.

## Proposed replacement

Add to `coding-loop/FR-352` and `coding-loop/FR-353`:

> Before it removes a worktree, gc SHALL list the files under it that its
> own account cannot remove. It SHALL remove each such file owned by
> another loop account by running the removal as that account through
> `lagrange-as` (`deployment/FR-076`), and SHALL NOT use `sudo rm` or any
> other account switch. When a file is owned by root or by an account
> that is not a loop account, or a removal through `lagrange-as` fails,
> gc SHALL leave the worktree registered and its tracked files whole,
> SHALL report each path it could not remove with its owner, and SHALL
> exit non-zero; it SHALL NOT leave a worktree partly deleted.

Add to `deployment/FR-357`:

> The daily timer SHALL run once per loop account through `lagrange-as`,
> so each account sweeps the temporary directories, worktrees and
> container cache it owns. The run SHALL write to the journal each path
> it could not remove with its owner, and the role SHALL make the files
> it installs under the loop's checkouts (such as the Ansible
> collections) owned by the loop account that uses them, not by root.

Add scenarios:

> `{#coding-loop/FR-352/S3}` Given a merged worktree that holds a file
> owned by a second loop account, when gc runs, then the file is removed
> through `lagrange-as` as that account and the worktree is gone.

> `{#coding-loop/FR-352/S4}` Given a merged worktree that holds a
> root-owned file, when gc runs, then the worktree is still listed by
> `git worktree list` with its tracked files intact, the output names
> the file and `root`, and gc exits non-zero.

> `{#deployment/FR-357/S3}` Given two loop accounts that each own a
> `/tmp/gl-*` directory older than 1 day, when the daily timer runs,
> then both are gone.

Replace the last sentence of design D4 with:

> Both go through the gc removal of `coding-loop/FR-352`: files of
> another loop account are removed through `lagrange-as`, and a trial or
> shadow that still holds a file nobody can remove is kept and reported.

## Behavior change?

**YES**

Today's text lets gc stop at the first permission error with a partial
tree and no report; the replacement makes gc switch accounts, keep the
tree whole when it cannot finish, report the paths and exit non-zero,
and makes the role change file ownership under the checkouts. A person
must decide.

## Blast radius

coupled
Capabilities affected: coding-loop, deployment, testing (design D4 for
the handback trial and shadow reaper of `testing/FR-1232`)

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] specs/deployment/spec.md
- [ ] design.md (D4)
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for coding-loop/FR-352, coding-loop/FR-353, deployment/FR-357, testing/FR-1232

## Alternatives considered

- `sudo rm -rf` from the sweep. Rejected: it breaks `deployment/FR-076`
  and widens the pool sudoers beyond `lagrange-as`.
- Make shared directories group-writable with a common loop group.
  Partial: it helps new files only and does not fix root-owned
  `.collections`; kept as a possible addition, not a replacement.
- Skip a worktree that fails and move on. Rejected: that is the measured
  leak, now silent.
- A size-triggered build cache prune (`--keep-storage`) next to the daily
  one, for the 6G per account growth. Left out of this SCR: the daily
  prune per account through `lagrange-as` already reaches every account;
  if the ceiling target still fails after one day of runs, it is a new
  change.

## Decision

By: the owner in the orchestrator chat
Date: 2026-11-13
Rationale: accepted whole: removal runs via lagrange-as as the owning account, the sweep reports what it could not remove, the role fixes ownership. Applied by the orchestrator under standing permission 12; blast radius coupled but contained to this change. contract.yaml change is carried in a patch.
