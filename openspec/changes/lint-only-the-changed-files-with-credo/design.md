## Context

A Gatehouse step with a `scope:` is narrowed by the project's planner
(`packages/gatehouse/lib/gatehouse/planner.ex:70-82`): under a
`gates: [preset:]` that is `Gatehouse.Planner.Diff`, otherwise
`Gatehouse.Planner.Whole`. `format` is the model: its step has
`scope: "format"` and passes the planned paths to the task
(`packages/gatehouse/lib/gatehouse/steps.ex:51-61`), and the planner gives
it the changed sources that still exist
(`packages/gatehouse/lib/gatehouse/planner/diff.ex:35-42`).

RESHER's precommit runs `credo --strict` on every file
(`resher@3affbe59fe25:mix.exs:226`). Its approved change 212
(`212-run-resher-precommit-through-the-gatehouse-preset`, branch
`draft/checks-speed-1121`) moves the RESHER gate onto the preset's steps
with declared inputs; with that, a step skips on unchanged inputs, but a
change to any `.ex` file still reruns a whole-tree credo.

## Decisions

### D1. The step

```
def step(:credo) do
  %Step{
    name: "credo",
    checks: "credo --strict finds nothing in the changed files",
    command: "credo --strict",
    scope: "credo",
    run: fn argv -> Mix.Task.run("credo", ["--strict" | argv]) end,
    fix: {:run, "mix credo --strict <file>, then edit what it names"}
  }
end
```

Credo reads its own `.credo.exs` and accepts file arguments, so the step
needs no config of its own. Credo checks that look across files
(duplicated code, module dependencies) see only the given files; RESHER's
prepush keeps the whole run (D3), which still catches them before a merge.

### D2. The plan

`plan("credo", paths, read)` is the `format` clause with `@source` limited
to `.ex` and `.exs` and the whole-run trigger `.credo.exs`. The same
`narrow/2` and `existing/2` helpers apply, so a deleted file is not passed.

### D3. Where it runs whole

A prepush, a `--all` step run and a project without the preset use
`Gatehouse.Planner.Whole` or run the step without paths, so credo checks
every file there.

Alternative rejected: adding `:credo` to the `:product` preset. Lagrange
itself does not run credo and a product without the dependency would fail
the step; a product opts in.

Alternative rejected: `mix credo diff --from-git-merge-base`. It runs the
analysis on both trees to compare issues, which costs more than one whole
run.

## Evidence

MEASURED 2026-11-23 on 130.17.17.61, read only: every line `Analysis took
N seconds (... running M checks on F files)` in the gate logs
`/home/dev1/loops/_loop/gates/*.log` changed since 2026-11-17 (about 6.5
days): 645 analyses, 56,816 s in all, median 76.2 s, p90 143.0 s. One log
shows `81.1 seconds (4.3s to load, 76.8s running 69 checks on 1408 files)`
(audit run of the same day), so loading credo is about 4 s and the rest
scales with the files.

ESTIMATED: a change of 10 files lints in about 4 s plus 10/1408 of 77 s, so
about 70 s is saved per precommit, about 2.2 hours a day at today's rate.

## Reuse record

- `Gatehouse.Planner.narrow/2` and `existing/2`, the `format` clause's
  shape.
- `%Gatehouse.Step{scope:}` as `format` uses it.

## Enforcement

- `testing/FR-1511/S1` to `S3` in
  `packages/gatehouse/test/gatehouse/planner/diff_test.exs`.
- `testing/FR-1511/S4` and `S5` in
  `packages/gatehouse/test/gatehouse/steps_test.exs`.

## Risks / Trade-offs

- **Cross-file checks in precommit.** A duplicate across an unchanged and a
  changed file is caught at prepush, not at the commit.
