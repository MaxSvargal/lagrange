## Context

See proposal.md, "Why". The hook on `main` (266418863) lists staged
files with `git diff --cached --name-only --diff-filter=ACMR -- '*.ex'
'*.exs' '*.heex'`, splits them into clean (working copy equals the
index) and partial, checks each partial file with `mix format
--check-formatted --stdin-filename`, then runs one `mix format` over
the clean files and stages them. Nothing consults the formatter's
`inputs`.

MEASURED 2026-11-15 on the owner's Mac (Elixir 1.20.4): in a directory
whose `.formatter.exs` has `inputs: ["lib/**/*.ex"]`, `mix format
x/a_test.exs` rewrote `x/a_test.exs`. A path on the command line is
formatted whatever the inputs say, so the filter has to be the hook's.
The same session timed a bare `elixir -e 'IO.puts(:ok)'` at 0.36 s
wall.

RESHER's `.formatter.exs` has `inputs: ["*.{heex,ex,exs}",
"{config,lib,test}/**/*.{heex,ex,exs}", "priv/*/seeds.exs"]` and
`subdirectories: ["priv/*/migrations"]`; `openspec/changes/**` is
outside it on purpose.

`format-a-commit-without-compiling-the-dev-env` (approved, in flight on
`lane/commit-hook`) rewrites the same two `mix format` calls to pass
`--no-compile` and to name, not refuse, files a missing plugin leaves
unformatted.

## Goals / Non-Goals

**Goals:**
- One membership decision, made before either `mix format` call, that
  equals the set `mix format` with no file argument would format.
- No compile and no Mix project load for that decision.

**Non-Goals:**
- A general glob library; the helper serves this hook only.
- Formatting a file Mix would not format even when its extension is
  Elixir's.

## Decisions

### D1. Membership is "what `mix format` with no argument would format"

A staged path is an input when it is in the union of: the root
`.formatter.exs` `inputs`, each expanded with `Path.wildcard(pattern,
match_dot: true)` from the top level; and, for each `subdirectories`
glob, each matching directory that holds a `.formatter.exs`, its
`inputs` expanded from that directory, recursively. This is how Mix
expands inputs when no file is given. A cross-check test (task 2.2)
runs `mix format` with no argument on a copy of the fixture and asserts
the files it changed are the helper's members, so a drift from Mix is
caught by a test, not by a product.

Alternatives: shell `case` globs or git pathspecs (rejected: neither
has Mix's `{a,b}` and `**` semantics, so `"{config,lib,test}/**/*.{ex,exs}"`
would need a translation that drifts); matching each path against the
patterns instead of expanding them (rejected for now: Elixir has no
public "does this path match this wildcard" function, and expanding is
what Mix does; revisit if task 3.1 measures it too slow).

### D2. A standalone `elixir` script beside the hook decides membership

`packages/gatehouse/priv/githooks/format-inputs.exs`, run as `elixir
"$(dirname "$0")/format-inputs.exs"` from the top level, reads staged
paths on stdin, one per line, and prints those that are inputs. It
evaluates each `.formatter.exs` with `Code.eval_file/1`, as Mix does,
and touches no Mix project, no `deps/` and no `_build/`, so it starts no
compile. Its name is not a git hook name, so `core.hooksPath` never
runs it as one (`fix-line` sets the precedent).

Alternatives: a `mix gatehouse.*` task (rejected: `mix` loads the
project and can compile, the cost `format-a-commit-without-compiling-the-dev-env`
removes); `Mix.Tasks.Format.formatter_for_file/2` (rejected: it picks
a formatter for a path but does not answer membership, and needs the
Mix project).

### D3. The filter applies to both lists, before any `mix`

The hook pipes its staged list through the helper and keeps only the
members, then splits clean and partial as today. A non-member is never
passed to `mix format` or `mix format --check-formatted`, so a partly
staged non-member is not refused (S4). With no member left, the hook
exits 0 before starting `mix`, as `verification/FR-1101/S3` does for no
Elixir file.

### D4. Non-members are passed over in silence

The hook prints nothing about a staged file outside the inputs. The
file is outside the formatter by the project's own choice, `mix format
--check-formatted` in `mix precommit` ignores it the same way, and a
merge that brings forty such files would print forty lines on every
land, training the reader to skip the hook's output. Alternative: name
each such file once (rejected for the noise; open question 1).

### D5. A failed membership read refuses as a failed format does

If a `.formatter.exs` cannot be evaluated, the helper exits non-zero
with Elixir's error, and the hook refuses the commit with the
`pre_commit.format_failed` repair line, as it does today when `mix
format` fails on the same file. Formatting every staged file as a
fallback would bring the defect back.

### D6. Merge commits need no branch in the hook

A merge's staged list is every path the merge changes against `HEAD`,
which is why the defect shows on land merges. D3 already keeps
non-members out of it, so the hook does not read `MERGE_HEAD` for
formatting; S3 holds the rule in a merge.

### D7. Composition with `format-a-commit-without-compiling-the-dev-env`

This change lands after it (`depends_on`). Both rewrite the lines
between the staged listing and the clean `mix format`; the filter of D3
sits before the split, so the `--no-compile` calls and the `unloaded`
reporting stay as that change writes them and see only members. The
helper of D2 compiles nothing, so the hook keeps that change's
no-compile assertion green.

### Reuse record (Principle XI)

- `Mix.Tasks.Format` (Elixir): owns the expansion; its no-argument
  path is the oracle in task 2.2, not a callable, for D2's reasons.
- `Mix.Tasks.Format.formatter_for_file/2`: per-file formatter choice,
  no membership; not adopted.
- `Path.wildcard/2`: adopted, the same call Mix makes.
- `packages/gatehouse/priv/githooks/fix-line`: the precedent for a
  helper beside the hooks; adopted as the pattern.
- `Gatehouse.GitFixture` and the `mix` recorder in
  `githooks_pre_commit_test.exs`: adopted for every scenario.
- `Gatehouse.Gates` changed-file listings: they pick files for gates,
  not formatter inputs; not adopted.

### Enforcement

`verification/FR-1290/S1` to `S4` in
`packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs`, run by
`mix precommit` and `mix prepush`.

## Risks / Trade-offs

- [The helper's expansion drifts from a future Mix] -> the task 2.2
  cross-check fails on the Elixir that drifts.
- [Expanding `**` inputs walks a large tree on every commit with Elixir
  files] -> task 3.1 measures it in RESHER; above one second, switch to
  per-path matching (D1 alternative).
- [A `.formatter.exs` that calls `Mix.*` evaluates differently outside
  Mix] -> D5 refuses with the error, which names the line; no product in
  `consumer_roots` does this today.
- [A product relied on the hook formatting files outside its inputs] ->
  `mix format` and `mix precommit` never did; the product adds the path
  to `inputs`.

## Open Questions

1. Should the hook name non-members once (one line: "left as staged,
   outside the formatter inputs: N files") instead of D4's silence? The
   choice changes no task.
