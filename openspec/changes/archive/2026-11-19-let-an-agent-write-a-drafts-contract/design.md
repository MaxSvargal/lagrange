## Context

See proposal.md, Why. Three places refuse an agent's write to a change's
`contract.yaml` today:

| Place | Package | When it runs | What it compares |
|---|---|---|---|
| `contract-guard.sh` | `gatehouse_openspec` | `PreToolUse` on `Write`, `Edit`, `MultiEdit`, `NotebookEdit`, registered by this repository's `.claude/settings.json` | the path only, `changes/(archive/)?<id>/contract.yaml` |
| `Gatehouse.OpenSpec.ProtectedPaths` (`protected-paths.sh`) | `gatehouse_openspec` | `PreToolUse` on `Bash`, from the plugin's `hooks.json` | each write target against the `readonly:` globs |
| `Gatehouse.Readonly` (step `readonly`) | `gatehouse` | the commit gate | the diff against the base against the `readonly:` globs |

An approval is recorded in the change's `.openspec.yaml`:
`Gatehouse.OpenSpec.Approve` (behind `mix gatehouse.openspec.approve`
and the loop's `approve`) sets `status:` from `draft` to `approved`, and
moves the proposed contract into `contract.yaml` when
`openspec: [proposed_contract:]` is set. An agent's diff never sets
`approved` (`verification/FR-1009`, `Gatehouse.OpenSpec.Status`).

`guard-an-agents-writes-from-the-readonly-setting` (approved, not
started) replaces the two hooks by one write guard; it runs the same
`readonly:` globs and takes the predicate below.

## Goals / Non-Goals

**Goals:** one rule, one predicate, asked by all three places.

**Non-Goals:** see proposal. The `proposed_contract:` path stays open in
every status, as today.

## Decisions

### D1. One predicate in `Gatehouse.Readonly`

`Gatehouse.Readonly.draft_contract?(root, ref, path)` is true when
`path`, relative to `root`, is `<dir>/changes/<id>/contract.yaml` with
`<id>` other than `archive`, the working tree's
`<dir>/changes/<id>/.openspec.yaml` reads `status: draft`, and `ref`'s
copy of that file is absent or reads `status: draft`. It lives in
`gatehouse` because the step does; `gatehouse_openspec` depends on
`gatehouse` and calls it. The status is read from the top-level
`status:` line (quotes and a trailing comment allowed): `gatehouse` has
no YAML dependency, and `Gatehouse.OpenSpec.Metadata.put/3` writes the
key as that one line. Alternative: parse with `Gatehouse.OpenSpec.Metadata`
(rejected: a dependency from `gatehouse` on `gatehouse_openspec`, which
`boundary` forbids).

### D2. Both sides must be a draft

A diff that moves an approved change back to `draft` and edits its
contract would pass a check of the working tree alone. The compared
commit's copy closes it: approved there means refused here. The step
compares with its base (`Gatehouse.Base.ref/1`), so a lane that started
from an approved change cannot edit its contract on any later commit.
The hooks compare with `HEAD`: they run before the write, at no base
resolution cost, and the step judges the whole diff at the commit.

### D3. The step drops the finding, not the glob

`Gatehouse.Readonly.check/4` already skips a ceiling raised by a person
per path (`raised_by_person?/4`). A draft's contract is one more
per-path pass beside it, for every kind (`added`, `modified`,
`deleted`). The glob stays in `readonly:`, so a contract is refused
again the moment its change is approved.

### D4. The hooks

`contract-guard.sh` starts no Mix (timeout 10 s): it reads the change's
`.openspec.yaml` with `sed` and `HEAD`'s copy with `git -C <change dir>
show HEAD:<path>`, the same two facts as D1. A path outside a
repository, or one `HEAD` does not hold, counts as absent. The refusal
names the status it read. `Gatehouse.OpenSpec.ProtectedPaths` calls
`draft_contract?(root, "HEAD", rel)` before it denies a resolved
`:write` target; a removed directory (`:tree`) is judged as before.

### D5. Enforcement

The rule's mechanism is the three places of the Context table, each
graded by a scenario of `verification/FR-1342` or `testing/FR-1035`
(`proposed/contract.yaml`).

### D6. Spec order with the guard change

`guard-an-agents-writes-from-the-readonly-setting` also modifies
`testing/FR-1035`. Whichever of the two archives second carries both
edits: the write guard of `verification/FR-1311` as the refusing hook,
and the draft exception of `verification/FR-1342`.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Gatehouse.Base.show/3` | Adopted: the compared commit's `.openspec.yaml` |
| `Gatehouse.Ceilings.raised_by_person?/3` | Pattern adopted: a per-path pass inside `Gatehouse.Readonly.check/4` |
| `Gatehouse.OpenSpec.Metadata` | Rejected for the predicate (D1); its `put/3` is why one line is enough |
| `Gatehouse.OpenSpec.Status.approval_findings/3` | Kept as is: it already refuses an agent's approval; it does not refuse a demotion, which D2 covers for the contract |
| `Lagrange.Loop.Steward.Deny` | Not touched: it reads contracts, it guards no write |

## Risks / Trade-offs

- [A draft's contract changes after a person read it] → The person or the
  orchestrator approves what the branch holds at approval; the contract
  is frozen from that commit on.
- [The hook and the step disagree on a lane cut from an approved change
  that a later base demotes] → The step is the judge at the commit; the
  hook only refuses early.

## Migration Plan

1. Land the predicate, the step, the two hooks and the docs.
2. RESHER takes the rule in its `CLAUDE.md`; its own hook follows when it
   moves onto `readonly:` or by a person's patch.
3. Rollback: revert the commit; the guards refuse every contract again.
