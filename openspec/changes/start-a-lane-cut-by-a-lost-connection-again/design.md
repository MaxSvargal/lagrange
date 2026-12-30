## Forward review

### Related changes

- `keep-the-lanes-through-a-memory-rush` starts killed lanes (`coding-loop/FR-12441`); this one adds a second way to be lost and shares its bound, so kills and cuts count together.
- `coding-loop/FR-2136` proves an account's egress; the same request says whether the model answers.

### Options

1. Read the agent's record `NAME.jsonl`: chosen. It names the cause, and it is there whoever launched the lane.
2. Read the unit's result: refused. The launcher's last command decides it, and on 2026-12-30 it was success.
3. Match the words of the message: refused. They change with the CLI; `terminal_reason` is a field.

### Load and time budget

One `stat` per record, a read of 64 KB for those that changed in the last day, one request of at most 10 s a pass, and only while a lane is cut.

### Resource bounds

Four starts a pass, two starts of a lane in six hours, records of the last day.

### Recursion and re-entry

The marker stands before the start and carries the record's time, so a pass that dies, or a start that fails, does not start the same cut twice.

### Failure and degraded mode

While the model does not answer nothing is started, no start is spent, and one item names the lanes. A lane that cannot be started opens `lane_cut:NAME`; the pass goes on with the others.

### Security and tenancy

n/a: the request carries no credential, and only lanes of the steward's own repository are started.

### Public interface

`Lagrange.Loop.Agent.Cli.egress/1`.

### Observability

The markers in the lane's report and the items `lanes_cut` and `lane_cut:NAME`.
