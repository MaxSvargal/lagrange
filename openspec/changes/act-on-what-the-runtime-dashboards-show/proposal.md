## Why

`watch-the-products-running-on-the-platform`
(`openspec/changes/watch-the-products-running-on-the-platform/proposal.md:1`) gives operators read-only
pages over the products' runtime: problems, hot paths, databases, errors
and log volume. On 2026-11-20 the owner limited that round to read-only
dashboards and asked for new proposals for v2. This is that v2: it turns
what the pages show into recommendations and bounded actions, so a
person can tune logs, fix hot paths and debug from the same place.

This draft is a proposal list to be split and specified once v1 is
running and has data. Each item below becomes its own change when it is
picked.

## What Changes

Recommendations (read-only, derived):
- **Log tuning.** For each `noisy` fingerprint, suggest a level, a
  sample rate or the call site to remove, with the bytes a day it saves.
  For each fingerprint over its burst cap, suggest folding it into a
  metric.
- **Query advice.** For each top statement, run `EXPLAIN` without
  `ANALYZE` on its normalised text, and suggest missing indexes from
  sequential scans on large tables. Flag N+1 shapes: one query name
  called more than 10 times under one parent span.
- **Pool and queue sizing.** Suggest a pool size from the queue time and
  busy share, and an Oban queue limit from the wait and run time.
- **Release comparison.** Diff each span name's percentiles, error share
  and log volume between two releases, as a "what this deploy changed"
  page.
- **Capacity forecasts.** For memory, atoms, the database size and
  connections, give a forecast reach-date at the trend, beside disk's.

Actions (each audited, operator only, bounded in time):
- Set a module's or the node's log level for N minutes, then revert.
- Start a bounded live trace (`:dbg` through a rate-limited wrapper) of
  one function or process for 30 s, with its output shown on the page.
- Take a sampling profile of a node for 30 s and show a flame graph.
- Inspect a process: its state size, mailbox head shape (no content by
  default), links and monitors. Kill it, behind a typed confirmation.
- Garbage-collect a process or the node.
- Cancel a long transaction (`pg_cancel_backend`) behind a typed
  confirmation.

Delivery:
- Send a problem from `monitoring-console/FR-020` through the existing
  alert routes, with its rule's severity and a quiet period.
- Open a draft OpenSpec change from a problem or a recommendation, with
  its evidence attached, for the loop to pick up.

Storage:
- Optional full traces for one service for a bounded window, kept 24
  hours, for a hard case the exemplars cannot explain.

## Non-Goals

- Automatic remediation without a person: every action is one click by
  an operator, audited, and reverts on its own when it is timed.
- Tenant-facing pages.
- New external services.

## Capabilities

### New Capabilities

None yet; each picked item adds its requirements.

### Modified Capabilities

- `observability`: actions on a node, profiling, traces.
- `monitoring-console`: recommendation and action pages.

## Impact

To be set per item. Actions need an audited command channel from the
console to a node. The likely carrier is the existing operator commands
(`Kernel.operator_commands/0`), invoked over the reporter's connection.

## Consumers

one (incubating)
