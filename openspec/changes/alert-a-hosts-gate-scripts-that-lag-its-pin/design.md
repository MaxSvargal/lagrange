## Context

Evidence is in proposal.md. The stamp (`deployment/FR-1603`) and the way to read a check host's stamp
(`deployment/FR-1604`) exist; the alert channel exists (`coding-loop/FR-1617`). This change joins them, against the pin
the host was asked to run rather than against `main` or `green`.

## Forward review

### Related changes

- Extends `deliver-every-landed-fix-to-its-hosts` (`coding-loop/FR-1915`) with one more deployed commit, and reuses the
  stamp reading of `keep-each-hosts-platform-pin-at-main` (`deployment/FR-1603`, `deployment/FR-1604`). Lane
  lgseatmix-1206 fixed the hang of 2026-12-06; this change makes the next one visible.

### Options

Two-way door: the finding is an alert only; removing it changes no gate or converge.

- A: the health pass compares stamp and pin (chosen): runs every pass, on every host, and uses the alert items.
- B: make the canary's `DRIFT` change its row: only on landings that touch the roles, and against `main`, not the pin.
- C: a converge timeout per tag: catches a hang, not a host never converged.

Open question for the approver: where the loop host finds the host repository. The draft takes a `host_repo:` setting
and falls back to the source record; if every loop host keeps the host repository at a known path, the setting can go.

### Load and time budget

One file read, one `git log -1 -- mix.lock` in the host repository and one ssh per check host per pass (10 s connect
timeout, as the canary).

### Complexity

O(check hosts) per pass.

### Resource bounds

One alert item per host at most.

### Recursion and re-entry

The pass reads only; the unread count lives in the alert's state and resets on a read.

### Failure and degraded mode

No host repository and no source record: no finding, one log line. An unreadable host: unknown for two passes, then an
alert with the stamp `unknown`.

### Security and tenancy

The ssh uses the key the canary already uses for check hosts; nothing new is stored.

### Public interface

Health settings `host_repo:` and `stamp_lag_hours`; finding key `delivery:stamp:HOST`.

### Observability

The alert names host, stamp, pin, age and the converge to run; `mix lagrange.loop inbox` lists it.

### Second and third step

Write a stamp for every role and compare each the same way.
