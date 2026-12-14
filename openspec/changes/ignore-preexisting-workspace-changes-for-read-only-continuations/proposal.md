## Why

Two app-change runs returned unreadable planner replies and spent eleven invocations on the same plan. The workspace already had edits. A successful harness status and nonempty workspace status currently count as continuation progress even when the role cannot write files. The decision and its tests are listed in the design's `## Evidence`.

## What Changes

Require the writing capability before workspace status can imply that a successful harness invocation ran out of room. Preserve explicit harness turn limits, writer continuation behavior, existing workspace files and completed stages.

## Impact

Only the engine stage decision and its tests. This branch uses the exact dependency pin of the initial consumer. The execution produces an isolated revision for integration.
