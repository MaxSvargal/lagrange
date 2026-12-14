## Context

See proposal.md, Why. The collector already runs as root on the health timer and writes one file per finding source; the health pass turns findings into alert items (`coding-loop/FR-1617`).

## Decisions

- **D1. One probe per check host per collector run.** A `ssh -o BatchMode=yes HOST true` with the loop's check-host key and a short connect timeout; its exit and stderr give the class.
- **D2. The streak lives in the file.** The collector reads its own previous `checkhost-HOST.txt` to carry the first failure's time and the count, so the health pass stays stateless.
- **D3. Person channel at once.** A refusing check host stalls every heavy run of the loop, so the item skips the usual age before it reaches the person.

## Forward review

### Related changes

- `route-every-loop-row-to-the-check-hosts-it-names`: the fix it names for `publickey` (drop HOST from `checks`) is that change's field.
- `alert-on-a-stalled-loop` (`coding-loop/FR-1617`): its alert item and resolution are reused.

### Options

Two-way door: removing the probe leaves the other findings as they are.

### Load and time budget

One ssh connection per check host per collector run, bounded by its connect timeout (10 s).

### Complexity

One probe loop in the collector script, one finding kind in the health pass.

### Resource bounds

One small file per check host, rewritten whole.

### Recursion and re-entry

None: the collector and the pass are oneshot units on a timer.

### Failure and degraded mode

A probe that cannot run (no key) is class `other` and counts; the rest of the collector still writes its files.

### Security and tenancy

The probe runs `true` only, with the key the loop already uses; nothing new is authorized.

### Public interface

Role setting `lagrange_health_checkhost_refusals`; finding key `checkhost:refused:HOST`.

### Observability

The item names the class, the first failure's time, the count and the fix; the file holds the last probe.

### Second and third step

Let the router skip a check host while its item is open.
