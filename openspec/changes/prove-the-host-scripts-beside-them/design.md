## Context

The oracles are Axonn's `deployment/FR-020/S3` and `FR-021` tests and
`sandbox/FR-313` tests, rewritten over a fixture product named `demo`.

## Decisions

- D1: the sandbox requirement takes a new id, `sandbox/FR-343`, because
  `sandbox/FR-313` already names the start gate in this repository.
- D2: no production code changes; the behavior exists and only its checks move.
