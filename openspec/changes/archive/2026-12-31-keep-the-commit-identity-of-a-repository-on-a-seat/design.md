## Context

See proposal.md, Why.

## Evidence

- Git takes an identity from the environment, then the repository, then the account's global file.
- The seat's own variables were never the cause: a lane-gate run that is no mix command had no such red.

## Decisions

- **D1. A global file for the run, not `git config` in the seat's clone.** The clone outlives the run, and a warm checkout a person placed is only read.
- **D2. The file includes the account's own global configuration first**, so `safe.directory` and URL rewrites stay.
- **D3. `user.*`, not `author.*` and `committer.*`**: git asks the latter first, even over a repository's own `user.*`.

## Risks / Trade-offs

- Until both scripts are converged, a new shim with an old seat commits as the seat's account. An old shim with a new seat behaves as before.

## Forward review

### Related changes

None; `deployment/FR-1676/S1`, a commit on the seat moves HEAD here with the caller's identity, holds.

### Options

Two-way door: the change can be taken back by one commit. Dropping the identity would leave commits made on a seat under the seat's account. Clearing the variables in each test would leave the next test to find it again.

### Load and time budget

Four `git config` calls per run.

### Complexity

One record and one file in place of four variables.

### Resource bounds

One small file in the run's directory, removed when the command ends.

### Recursion and re-entry

A mix the command starts inherits the file by its path.

### Failure and degraded mode

A caller with no identity sends none, and the seat's own applies.

### Security and tenancy

The record holds the name and address the variables held; it is sent to the same host.

### Public interface

The SPEC record `u:NAME <EMAIL>`, between the two scripts alone.

### Observability

The commit's author.

### Second and third step

None.
