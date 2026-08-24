# Commit messages and branch names

The audience is whoever runs `git log` on this repository at 2am eighteen
months from now, trying to work out why a line exists. Usually that is you,
and you will not remember.

`.githooks/commit-msg` enforces the mechanical half. This file is the half
that needs a person.

## The subject line

One line, imperative, capitalised, no trailing period, 50 characters if you
can and 72 at the outside.

Imperative because git itself writes that way. `Merge branch 'main'`, not
`Merged`. The test is whether the subject completes the sentence "applying
this commit will ...". Git's own `SubmittingPatches` puts it as "describe your
changes in imperative mood", and the hook catches the openers people actually
slip into (`Added`, `Fixed`, `Updates`).

Seventy-two is a hard limit because `git log` indents its output by four
columns and GitHub truncates the rest. Fifty is the target because that is
what fits `git log --oneline` next to a hash and a branch decoration, and
because a subject you cannot say in fifty characters is usually two commits.

### Say what changed and why, in the subject

The convention this repository already had, and which is worth keeping, is a
subject that carries the reason:

    Commit the iteration that ends the run, because it never was
    Count zero artifacts as zero, because it counted them as one bad one
    Refuse a contract the oracle only appears to grade

Each one names a behaviour and the reason it is wrong. Compare the version
most repositories would have written:

    Fix checkpoint bug
    Fix artifact count
    Update contract validation

Those are searchable for nothing and explain nothing. The extra fifteen
characters buy the entire point of the commit.

When the `because` clause will not fit, drop it to the body rather than
truncating the subject into nonsense.

## The body

Wrap at 72. Explain what was wrong and why the change is the right answer, not
what the diff already shows. A reviewer can read the diff. They cannot read
what you tried first.

Four things belong in a body here and rarely anywhere else:

The failure that prompted it, with the run id or the reproduction if there is
one. `Run 20260824T131344 ended rc=0 converged with 45 tests failing` is worth
more than any description of the fix.

Measurements. This repository grades itself against numbers, and a commit that
claims an improvement without one is a claim nobody can check later. `Measured
on the host: 60s, 760 tests, zero failures`.

What now covers it. Name the test cases, so the next person can tell whether a
later refactor still exercises the thing. `Three cases, each of which fails
without its fix: tick_all_break, baseline_subtract, and touch_app`.

What you decided not to do, when the alternative was tempting. This is the
part that stops the same argument being had twice.

Blank line between subject and body, always. Git treats line one as the
subject and everything after as the body, and a message with no blank line has
no body at all as far as every tool is concerned.

## Trailers

Every agent-assisted commit carries:

    Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>

Trailers go last, in their own block after a blank line, one per line, in
`Key: value` form so `git interpret-trailers` and GitHub can parse them. Use
`Refs:` for an openspec change id and `Fixes:` for an issue.

## Why not Conventional Commits

`feat(scope):` and `fix(scope):` exist to drive automated changelogs and
semantic version bumps. This is a private umbrella application. Nothing is
published, no version is derived from the log, and no changelog is generated.
The scheme would cost twelve to eighteen characters of a subject line that
already runs to a median of 65 here, and it would buy a machine-readable type
tag in place of a human-readable reason.

If a package in `apps/` is ever published from this repository, revisit it for
that package alone. Until then the `because` clause is doing the job the type
prefix would do, and doing more of it.

## Branch names

Branches are read in pull request lists and `git branch` output, so they get
the same treatment as subjects: lowercase, hyphenated, no dates, no initials,
no ticket numbers alone.

    change/<openspec-change-id>   implementing a change folder
    fix/<slug>                    a repair with no change folder behind it
    chore/<slug>                  tooling, docs, dependencies
    spike/<slug>                  throwaway, never merged

`change/` is the important one. Every substantive piece of work in this
repository is an openspec change, the change id is already a kebab-case verb
phrase, and reusing it verbatim means a branch, a directory under
`openspec/changes/`, and a pull request all carry the same name. Anything that
has to be correlated by hand eventually will not be.

    change/studio-canvas-selection
    fix/openspec-yaml-was-agent-writable
    chore/commit-conventions

Two prefixes are reserved and neither is yours to use. `loop/` is created by
`.loop/run.sh`, one per run, as `loop/<change-id>/<run-id>`. The change comes
first so that a listing of a week's runs sorts by what the runs were for; the
run id is last because two runs of one change must not collide.

    loop/authorization-record-expired/20260825T101530

`claude/` is what Claude
Code names a fresh worktree, and those names are generated rather than chosen:
`claude/loving-lichterman-e2b4ae` says nothing about the work. Rename to a
`change/` or `fix/` name on the first substantive commit, before a pull
request exists and while renaming is still free.

## References

Tim Pope, "A Note About Git Commit Messages" (2008), tbaggery.com. The origin
of the 50/72 convention and the reasoning for both numbers.

Chris Beams, "How to Write a Git Commit Message" (2014), chris.beams.io. The
seven rules, and the clearest argument for the imperative mood.

`Documentation/SubmittingPatches` in git.git. The project's own house style,
including imperative mood and the trailer block.

Pro Git, chapter 5, "Contributing to a Project", git-scm.com/book. Commit
guidelines from the same source as the tool.

conventionalcommits.org. The specification declined above; read it before
overturning that decision.
