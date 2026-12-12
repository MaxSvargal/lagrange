## Context

`{hold:}` and `{skip:}` (`coding-loop/FR-430`) stop the loop on a task but keep the change open: it ends `waiting`, is never finished and holds its dependents. A deferral is the other way round: the work is out of the plan, so nothing may wait on it. The roadmap, the readiness check, the watch, the runner's finish and the archive check each asked "is every box ticked" on their own; one rule now answers for all of them.

## Decisions

- **One reader, one rule.** `Gatehouse.OpenSpec.Tasks.deferred?/1` reads the marker; `Gatehouse.OpenSpec.DependencyMet.finished?/1` (every task ticked or deferred, at least one task) is the finish rule the roadmap, readiness, the runner, the watch row and `Lagrange.Loop.Blocked`'s landed check call. A change whose every task is deferred is finished too: it holds nothing, and a person who wants it gone from the plan marks the whole change instead.
- **The picker does not see a deferred task.** `Lagrange.Loop.Tasks.runnable?/1` leaves it out, so it is neither run nor `skipped`; a skip would make the change `waiting` and hold its dependents, which is exactly what a deferral must not do. `Tasks.open/2`, the planner and the lock reader follow, as they already read `runnable?/1`.
- **The change marker is metadata.** `deferred: WHEN` in `.openspec.yaml`, a key `Gatehouse.OpenSpec.Status` now knows; any non-empty value (`v3`, a milestone, a date) defers the change, and the value is shown. The status stays as it is (`approved`, `in-progress`), so lifting the deferral is deleting one line.
- **A deferred change keeps its wave.** The roadmap keeps computing waves over it, so the chain of what waits on it stays visible; it is in state `:deferred`, never `:startable`. A dependent's dependency on it is decided by `verification/FR-1293` as before (what the dependent cites may already have landed); when unmet, its reason says "is deferred until WHEN" and the roadmap lists the dependent under the deferred change. The chain figures drop it from every count and list it apart.
- **The archive keeps deferred tasks where they are.** An archived change's `tasks.md` keeps a deferred task with its open box and marker; the archive index and `git grep` find it. No second register.
- **An unreachable source is recognised from the note, not probed.** The runner does not dial the host: the note's evidence must match a network failure and name a public host name; an IP address, `localhost` or an ssh connection means a machine of ours, which still goes to a person. The host test is lexical (a two-letter or common generic top-level domain, not a source file extension), so `lagrange.focus` or `lib/a.ex` is not a host.

## Risks

- A note that names a public host in passing while the real blocker is local would be sent back once; the coder then names the local evidence, which routes as before.
- A product that relied on a deferred task staying open in the totals now sees smaller open counts; the deferred figure beside them keeps the work visible.
