## Context

`mix prepush` records `prepush<TAB>commit<TAB>tree` in `_build/prepush.passed` when every step passed on a clean tree (`testing/FR-940`). The hook reads it through `Gatehouse.Gates.passed?/3`, which matches on the first two columns. A loop host's checkout writes the same file.

## Goals / Non-Goals

Goal: a pass from a loop host lets the same tree push without a second local run. Non-goal: any new trust mechanism (see the proposal).

## Decisions

### D1. Import copies a row; it does not run a gate

`Gatehouse.PassImport.import_pass/5` checks, in order: the gate name is a plain identifier, the commit resolves locally, the local tree is clean at it (`Gatehouse.Gates.clean_head/1`, the rule `record_commit/3` uses), then reads the remote ledger through `runner:` (default `ssh -o BatchMode=yes <target> cat -- '<path>'`), and finds a row for the commit whose tree is the local one. It appends `gate<TAB>commit<TAB>tree<TAB>from:<target>`.

The local checks run first so a dirty tree costs no ssh round trip.

### D2. The fourth column is tolerated by the reader as it stands

`passed?/3` matches the prefix `gate<TAB>commit<TAB>`, so no reader changes; S4 pins it.

### D3. A target is never an ssh option

`parse_remote/1` refuses a target that starts with `-`, and the path is single-quoted for the remote shell.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.Gates.record_commit/3` and `clean_head/1` | `clean_head/1` reused (made public); the write differs because the import records another commit than HEAD's run. |
| `Gatehouse.Gates.ledger/2`, `passed?/3` | Reused unchanged. |
| `mix gatehouse.passed` | Refusal text extended. |
| `accept-a-reference-host-prepush-pass-in-the-push-hook` | Not reused: a signed-note design for a different trust model; this change needs only the owner's one-proof rule. |

## Enforcement

`testing/FR-1111` is tested in `packages/gatehouse/test/gatehouse/pass_import_test.exs` through the `runner:` seam, over a fixture git repository. `docs/agents/gates.md` carries a `(check: ...)` pointer.

## Risks / Trade-offs

- [The host's ledger is trusted as written] → The tree equality ties the row to this exact content; a forged row needs write access to the host's checkout.
- [A host and a local ledger drift] → The import appends only a matching row, so a stale row cannot match a new tree.
