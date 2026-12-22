## Context

The runner records each gate run as a `gate_run` event with its class and cause (`coding-loop/FR-1925`), and a `harness` red starts no coder turn (`coding-loop/FR-1926`). The health pass turns a finding into one alert item and closes it when the finding is gone (`coding-loop/FR-1617`). Nothing compared the runs of different changes.

## Decisions

- **D1. The recorder signs, the health pass only reads.** The log is at hand when the run is recorded; the pass reads events and opens no log.
- **D2. The cause is part of the signature.** A message such as "not formatted" says nothing alone; with its step or its tests it does.
- **D3. A broken dependency is signed by its name.** rebar compiles in parallel, so the first file it names differs between runs of one fault. The alert still shows that first line.
- **D4. The alert stays open until a green run.** Two faults that alternate would otherwise open and close it at each pass.
- **D5. A lint or defect counts only outside its change.** Three changes that each fail `format` on their own files share a message, not a reason.
- **D6. The cause stays `cold-build` for a lock mismatch.** It is the cause `coding-loop/FR-1925` already gives a missing or uncompiled dependency, and the runner refetches on it.

## Evidence

MEASURED 2026-12-22 by lane lgrepeat-1222 over the 156 gate logs of the last 40 hours on 178, read as red by `Lagrange.Loop.GateClass`: 45 logs of 18 loops hold the broken `yamerl` dependency, all class `harness`, cause `cold-build`, one signature.

## Forward review

### Related changes

- `cut-red-and-harness-gate-time` owns the class and the harness rerun; this change reads both and edits neither text.

### Options

Two-way door: three added event fields and one check. Alerting from the class alone was refused, because one class holds many reasons.

### Load and time budget

One query per pass over the index on repository, kind and time. The recorder scans a log it has already read.

### Complexity

O(reds since the last green), at most 200.

### Resource bounds

The query reads 7 days and at most 200 events over all repositories. An event grows by at most 400 bytes.

### Recursion and re-entry

A second pass finds the same key and opens nothing.

### Failure and degraded mode

A check that raises is one finding of `coding-loop/FR-10325`; the other checks run. A log with no error line is signed by its cause. A repository with no gate run in 7 days has its alert closed.

### Security and tenancy

n/a: the loop's own database and logs, no tenant data.

### Public interface

The limit `same_reds` of the health pass, overridable like the others. No new command or setting.

### Observability

The alert names the reason, the changes, the seats and the first log; the events hold the signature.

### Second and third step

The steward can act on `gate:repeat:` by its key, and the watch can hold new runs while it is open.
