## Context

See `proposal.md`, Why. The method, the identity mapping, the scripts and
the citation proof are those of `split-the-coding-loop-and-verification-specs`
(its D1, D4, D5 and D6), which is `split-the-testing-spec-by-subject`
applied to more specs. This change adds nothing to the method.

## Goals / Non-Goals

**Goals:** `deployment` well under the cap with room for what open changes
add; no citation edited or dangling.

**Non-Goals:** renumbering; any text change; the shared-host group.

## Decisions

### D1. Grouping by subject

The requirements were grouped by title and moved whole:

- `host-hardening`: the hardening of a host as read back from the
  machine (deployment FR-006, FR-009 to FR-019): kernel capabilities, the
  edge, listeners, administrative access, the firewall, secrets, memory
  pressure, updates and logs.
- `host-backup`: the backup a deploy takes before setup, the escrow keys,
  the restore guard and the passphrase rules.
- `loop-host`: what a loop host provides to the coding loop: its checkout
  that follows the mirror, its accounts and plugins, prepush runs and
  seats, the mirror hook and its shared pass store, the staging row behind
  basic auth, the database limit and the apt packages.

`deployment` keeps the release build, migration safety, the pipeline, the
platform names, the sandbox gateway, host status and the shared host.
Names `host-hardening`, `host-backup` and `loop-host` are proposals for the
owner (the hand-back asks).

### D2. Seven ids wait for open changes

The scan of `openspec/changes/*/specs/deployment/spec.md` on 223de52c0
found nineteen ids that open changes MODIFY; seven are inside the three
groups and stay in `deployment` until their change archives: `FR-147`
(`harden-the-shared-host`), `FR-253`, `FR-258` and `FR-295`
(`stabilize-the-loop-and-main-gate`), `FR-257`
(`bound-the-prepush-plan-and-stop-it-at-the-first-red`) and `FR-262`
(`spread-turns-over-one-loops-accounts`,
`stabilize-the-loop-and-main-gate`). The rest (`FR-072`, `FR-086`,
`FR-094`, `FR-202` to `FR-206`, `FR-209`, `FR-247` to `FR-252`, `FR-284`)
are outside the groups. Task 1.1 rescans at the start of the apply.

The 128 requirements that open changes ADD to `deployment` are not edited
(see `split-the-coding-loop-and-verification-specs` D3).

### D3. One order with the other split

This change runs after `split-the-coding-loop-and-verification-specs`
because it needs the generalised `check_split.exs` and `split_specs.exs`
(that change's tasks 2.1 and 2.2). The two touch no common id: their
sources differ.

## Risks / Trade-offs

- `loop-host` holds subjects that `coding-loop`'s `loop-resources` and
  `landing` also name. The first is the machine's provisioning, the others
  are the loop's own behaviour; a requirement that reads across both stays
  where its id says (the identity mapping hides the directory).
- A reader who maps a prefix to a directory looks in the wrong file.
  `mix gatehouse.openspec.show deployment/FR-NNN` finds the file by id.
- The numbers drift: task 1.1 re-measures.

## Migration Plan

Archive applies the four deltas. In the archive commit: write each new
spec's Purpose and run `mix gatehouse.openspec.lock --write`. Rollback is a
revert of the archive commit.
