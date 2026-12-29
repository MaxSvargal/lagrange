# SCR-001: scripts that are rendered, sourced or read keep mode 100644

Status: accepted

Recommended: accept; add an exception rule to `testing/FR-1237` for files that are rendered, sourced or read as data.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: spec cannot be met as written
Criterion: `testing/FR-1237`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

A tracked file that starts with `#!` is committed at mode 100755.

## Why the loop cannot satisfy it

Eighteen tracked files start with `#!` and are not executed from the
checkout, so mode 100755 means nothing for them:

- fourteen Ansible templates (`*.j2` under `priv/ansible/roles/*/templates/`)
  are rendered by the role, which sets the mode of the file it writes;
- `gate-lib.sh` is sourced by the gate scripts beside it;
- three `nftables.conf` files (two test fixtures and one role file) are
  loaded by `nft -f` or read by tests as data.

Eight other files were executed directly and are now 100755.

## Fault layer

Spec

The rule has no exception for rendered, sourced or data files.

## Options

1. Accept an exception rule: a path under `priv/**/templates/`, a sourced
   library, or a fixture or config read as data may stay 100644.
   The step keeps an allow-list of exactly these 18 paths and names this SCR.
2. Strip `#!` from these files. Rejected: a template keeps its shebang so the
   rendered file runs, and `nft -f` files use it as their loader line.

## Decision

Rationale: option 1 is accepted, the `testing/FR-1237` exception for rendered, sourced or data files with its 18-path allow-list; task 5.1 already applies it in `ops/lib/gates.ex`.
By: person (standing permission 13; owner 2026-11-14: "continue fully autonomously, accept all proposals and agree on my behalf")
Date: 2026-11-15
