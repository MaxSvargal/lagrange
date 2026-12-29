## Context

The pooled reference is 560 words, with user-invoked skills excluded. Comment lengths are review prompts. Neither counter measures whether the next task succeeds. Keep the configured limits visible. Do not adjust a protected row just to turn a run green.

## Decisions

Use the existing advisory bit on the size finding only. Router findings retain their normal severity. The workspace comment rule uses the existing report flag. The command lists the same locations. A bad invocation, a broken input, a missing safeguard or a resource failure remains a separate error.

The current 6000 byte pack limit contains optional context. The caller still owns the task. Prefer named modules and the module that defines the named function before spending the six fallback slots. Reserve space for a repair before clipping a long error. Order distinct causes before repeated locations within the existing 20 entries. Keep separate locations, available log links and full gate output. No extra call to a model or new gate.

Before imposing a new stop, compare representative tasks with and without it on the same base. Record units, workload, version, false stops, missed faults, wait and cost per accepted task including repairs. Check the threshold and both neighbours. A justified hard bound must be enforced in its native units. Revisit on workload, model or tool changes. Record observations in the existing decision or measurements, with no new checklist gate.

## Reuse record

Use Gatehouse.Finding, Gatehouse.SourceRules, DocRules.Limits, Pack and Prompt. The change budget-the-ratchets-with-headroom controls who owns a row and when it is reported. Keep verification/FR-1094 for explicitly hot documents. Switching the workspace selection to ordinary byte diagnostics requires a person-owned configuration change.

## Risks / Trade-offs

Advisories may be ignored. Review real regressions and sample the next run before increasing severity. Revert the affected check independently if a consumer loses a diagnostic.

## Forward review

### Related changes

The ratchet headroom change keeps ownership of the ceiling rows. This change decides which findings are advice.

### Options

Two-way door: restore the previous severity independently of the counters. Raising every limit would move the false refusals and hide useful trends. Keep the counters and their locations.

### Load and time budget

Use the existing source scan and the findings already collected. No extra gate or model turn is required.

### Complexity

Group findings by cause in one pass. Keep the earliest occurrence of each cause ahead of repeated positions.

### Resource bounds

The context pack retains the configured byte limit. The repair prompt keeps its maximum finding count and per-line allowance.

### Recursion and re-entry

Building a prompt reads prior findings once. It never invokes the gate that produced them.

### Failure and degraded mode

A missing router entry still fails. A clipped preview retains a repair hint when available and the full finding remains in the log.

### Security and tenancy

Only existing diagnostic text and paths enter prompts. No additional data source or credential is needed.

### Public interface

Callers receive the existing finding shape. The comment command reports source positions and succeeds on length alone.

### Observability

Compare size-only refusals per run and inspect whether unrelated faults stay visible in the first repair prompt.

### Second and third step

The owner enabled advisory workspace sizes on 2026-12-17. Recheck the sample when models or the injected context change.
