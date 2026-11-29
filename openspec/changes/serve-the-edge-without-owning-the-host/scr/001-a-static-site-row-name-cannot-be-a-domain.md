# SCR-001: a static site row cannot be named after its domain, so the hand-made site on dev1 cannot be adopted

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: let a static row's `name` be a file stem that may hold dots (a domain-style name); the contract text stays as it is, only design D4 changes.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-401`
Iterations affected: 0 (found by hand on 2026-11-15 doing person task 4.5)
Cost to date on this criterion: $0.00

## Current text

Design D4 of this change:

> `name` (file stem, an account-style name)

The requirement `deployment/FR-401` says only "A row ... with `name`, ... SHALL render to `NAME.caddy`" and "A hand-made file at the target name that lacks the header SHALL stop the converge ... unless the row sets `adopt: true`". It does not restrict the form of `name`. The code (`LagrangeHost.ServeEdge`) restricts it to `[a-z_][a-z0-9_-]{0,31}` with the hint "is an account-style name".

## Why the loop cannot satisfy it

The hand-made static site on dev1 is `/etc/caddy/serve/wedding-dresses-cheap.com.caddy`. The role adopts a hand-made file only at `<row name>.caddy` (`tasks/serve_static.yml`). The row name `wedding-dresses-cheap.com` is refused by `check_static/1` because of the dot. A row named `wedding` would make the role write a second file `wedding.caddy` for the same domains while the foreign file stays (`kept-foreign`), and Caddy refuses duplicate site addresses. So the existing site can be adopted under no allowed name, and `FR-401` S3 cannot be exercised on the one site it was written for.

The account-style rule is a leftover of the serving rows, whose `name` becomes a Unix account. A static row has no account: its `name` is only a file stem, so the rule protects nothing there.

## Fault layer

Plan

`deployment/FR-401` and its scenarios do not say what a valid `name` is; only design D4 and the code do. The contract and the specs need no edit, so this is a plan fix (design D4, a task) and not a contract change.

## Proposed replacement

Design D4, first line, replace `name` (file stem, an account-style name) with:

> `name` (the site file stem: lowercase `a-z`, `0-9` and `-`, with `.` allowed between them, so a hand-made file named after its domain can be adopted; it starts with a letter or digit, ends with a letter or digit, has no `..` and no `/`; at most 128 characters)

The serving rows keep the account-style rule. The rule applies to static rows only.

## Behavior change?

**NO**

Every name valid before stays valid and renders the same file. The only new input accepted is a name with a dot, which earlier was refused with a finding. No contract scenario names the form of `name`. The pre-adopt copy and the keep list use the name as a file stem and are unchanged. A dotted name cannot equal a serving row's account-style name, so the collision check is unchanged.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml (no change)
- [ ] specs/deployment/spec.md (no change)
- [ ] tasks.md (task 4.6 added)
- [x] tests for `deployment/FR-401` (S2 extended in `test/loop_serve_edge_test.exs`)

## Alternatives considered

A separate `file:` field on the row (the file stem to adopt, `name` stays account-style). Rejected: it adds a second key that must be kept equal to the file the owner sees on the host, a second collision check (two rows may name one file), and a change to the role's file path and to `FR-401`'s text ("render to `NAME.caddy`"), which would need a contract edit. Allowing dots in `name` changes one regex and nothing in the contract. The spec does not make this worse: it never fixed the form of `name`.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; commit 2ec2315532 (2026-11-15) made design D4's name a domain-style file stem, added and ticked task 4.6, and gave LagrangeHost.ServeEdge.check_static/2 the dotted pattern with its test; contract and specs needed no change.
Superseded-by: commit 2ec2315532 (Static row names may be domain-style)
