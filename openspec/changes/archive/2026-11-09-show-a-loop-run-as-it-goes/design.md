## Context

Every phase of a run is already a `record/5` event. Nothing reads them while
the run goes.

## Decisions

### D1. The sink is the event path

`record/5` hands each event's kind and data to `Progress.line/2`; a line goes
to the `progress:` function in the run's state, if there is one. The only
other call is "coder session started", printed before a turn because the
turn's own event comes after it, which is the silence this fixes. The mix task
passes `Mix.shell().info/1`, so tests that pass no function stay quiet.

### D2. The title rides the `task_started` event

`task_started` gains `title`, the task text on one line cut to 120; the line
cuts it to 60.

### D3. One subject shape, in the shared function

`TaskCommit.message/3` builds the subject for the loop and for a lane, so the
cut lives there. The first sentence ends at a period followed by a space or the
end of the first line (`3.5` and `lagrange.loop` do not end it); over 50
characters it is cut at the last space.
