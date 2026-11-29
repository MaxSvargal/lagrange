## Context

A lane proves itself on 178 with `affected` or a step; the queue then trusts it. The train runs the cheap and source steps first and finds what the lane never ran.

## Decisions

- **D1. One named gate, `lane-ready`.** It is a list of existing steps, not a new check: `affected`, `sobelow`, `package_surface`, the api snapshot, `openspec.check`. The list lives in `ops/lib/gates.ex` beside the others.
- **D2. Keyed by tree.** The record names the tip's tree, so a merge commit with the same tree reuses it.
- **D3. The queue reads, never runs.** Adding an entry looks up the record; no record, or a red one, refuses with the step names.
- **D4. Cheap first.** The steps run in the order of `run-a-gates-cheap-tier-first` and stop at the first red when `keep-going` is not set.

## Evidence

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:177`: the usage line lists no gate that runs the train's cheap steps.
- `ops/lib/gates.ex:200`: `openspec.check` is a prepush step only.
- `~/orch/trainq/events.log:3037`: the coder_prompt red of lgtaskpack, fixed by lgtaskfix.

## Risks / Trade-offs

- [A new gate adds a 178 run per lane] -> the steps are the cheap tier; no test suite runs.
- [A stale record after main moves] -> the record keys the tree of the tip; the train's merge still proves the merged tree.

## Open questions

- Should the record also bind the base commit (recommended: no; the train merges and re-proves)?
