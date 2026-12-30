## Context

`coding-loop/FR-10242` made a template that does not build a red of the tree, so that a broken migration reaches its author at once. It reads every failed build as one.

## Evidence

The log of loop 974193bf's gate, 2026-12-29: `** (MatchError) no match of right hand side value: {:error, %DBConnection.ConnectionError{message: "... timed out ... 15000ms"}}` from the product's release step that makes partitions. The same tree built on the next run.

## Decisions

- **D1. The error block decides**, from the first output line that starts with `** (`. A log line such as `[error] Postgrex.Protocol ... disconnected` stands above it and does not count: connections drop in builds that pass.
- **D2. `Postgrex.Error` in the block wins.** The server answered, so the statement is wrong; in doubt the tree is red.
- **D3. The fault is raised as `DBConnection.ConnectionError`**, which `clone_with_retry/6` already takes. No second retry is written.
- **D4. The loop reads the raised line only.** The retry prints the same words in `the test server failed (...)`; a run that recovered keeps its own verdict.

## Risks / Trade-offs

- [A statement that always passes 15 s is named the seat's] -> its message quotes the error, and the environment holds of the loop reach the orchestrator after their retries.
- [A second build costs minutes] -> once in a run, and only where the run was lost before.

## Forward review

### Related changes

- `build-the-migration-chain-before-a-landing` (`coding-loop/FR-10242`): the red of the tree; unchanged.
- `replace-a-full-test-server-no-run-uses` (`testing/FR-12196`): a server that refuses connections; it uses the same retry.

### Options

Two-way door: one function of the kit and one pattern of the loop, no stored state. The other way, retrying any failed build, would hide a broken migration for one build and answer nothing on the second.

### Load and time budget

One more build in a run that lost its first.

### Complexity

One private function in the kit, one predicate in the loop.

### Resource bounds

The build database is dropped before the second build, as before every build.

### Recursion and re-entry

The second build is not retried.

### Failure and degraded mode

An output without an error block is a red of the tree, as before.

### Security and tenancy

None: test servers only.

### Public interface

`Lagrange.Loop.Verdict.template_lost?/1` is internal to the loop.

### Observability

The run prints `the test server failed (the test template build lost its database: ...); starting it again`.

### Second and third step

Count these lines on the check host; many of them mean the host admits too much work.
