## Context

`Lagrange.Engine.Test.RecordedRuns` and `Lagrange.Engine.Test.ReusePipeline` already drive a counting-tool stage in an executor mode. The new scenarios reuse them; the fail-next-store hook is `Executor.Recording.fail_next_put/1`.

## Decisions

### D1. One requirement, eight scenarios

The eight Axonn scenarios share one fixture and one subject, so they are one requirement beside `engine/FR-614` rather than eight.

### D2. The store-failure test runs `async: false`

`fail_next_put/1` writes application configuration, so the file does not run beside others.
