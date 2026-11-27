## Context

`accelerate-the-build-agent` design D6 holds the measurement and the shape. This change builds it, in the first consumer's tree, once the pieces D6 names as missing exist: a process that outlives a step, a per-sandbox secret, a health check, a cold fallback and a test kit with a real sandbox.

## Decisions

### D1. One node per sandbox and build directory

The node is keyed like the mix turn of `sandbox/FR-312`: `{sandbox, env}`, with `nil` for `dev` and unset. It starts on the first read-only step and stops with the sandbox, so it never outlives what it builds.

### D2. A secret per sandbox

The cookie is random per sandbox start, held only in the sandbox's process memory and in the node's argv inside the sandbox. Nothing outside the sandbox can reach the node.

### D3. Warm only where a rerun is equal to a cold run

Read-only tasks go warm. `test`, `compile` and `ash.codegen` stay cold. A task list, not a guess, decides, and an unknown task runs cold.

### D4. A cold fallback that the caller cannot tell apart

A node that misses its health check, or whose build directory's code changed since it started, is stopped and the step runs cold. The caller gets the same output and status as a cold run.

## Risks / Trade-offs

- Warm and cold output could drift: the oracle compares both for each warm task.
- A stuck node holds memory: its lifetime ends with the sandbox, and the health check stops it earlier.

## Open Questions

- Whether the product-side batching of D6 (`mix do a + b + c`) lands first and changes the gain enough to drop this change.
