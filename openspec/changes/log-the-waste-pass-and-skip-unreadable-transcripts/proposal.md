## Why

The nightly waste pass `lagrange-waste.service` failed on 2026-11-30 at 02:10Z with exit 1 after 21 s of CPU, and nobody but root can say why: the unit prints to the journal, which the loop accounts cannot read, so the alert `unit:system:lagrange-waste.service` names the unit and nothing else (`lagrange@a38b3fcc8:packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex:155`, `lagrange@a38b3fcc8:packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-waste.service.j2:15`).

The most likely cause is a transcript the steward cannot read. `Lagrange.Loop.Waste.scan/3` opens every transcript of the last day with `File.stream!` (`lagrange@a38b3fcc8:packages/lagrange_loop/lib/lagrange/loop/waste.ex:60`), which raises on the first file it cannot open, and the mix task exits 1. On 130 the newest transcripts are made `-rw-------` under a default ACL, so the steward's `r-X` entry has the effective rights `---` (design Evidence).

## What Changes

- **The pass skips what it cannot read (`coding-loop/FR-1965`).** A transcript that cannot be read is named on stderr as `unread PATH: reason`, the other transcripts are recorded and the pass exits 0 (the user rule: tolerate and log, the next stage sees it).
- **The failed unit's alert carries its last log line (`coding-loop/FR-1965`).** The collector writes `lasterr-system.txt` and the health pass appends `last line of UNIT: TEXT` to the unit's finding.
- **The unit logs to a file the loop group reads (`deployment/FR-1931`).** `lagrange-waste.service` appends stdout and stderr to `waste.log` in a directory of the loop group, and the health unit tells the collector which log belongs to which unit.

## Non-Goals

- Granting the steward read of mode 0600 transcripts: that needs the accounts' umask or a periodic `setfacl` mask, a person's host decision (design D4).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1965` added.
- `deployment`: `deployment/FR-1931` added.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Waste`, `Lagrange.Loop.HealthPass.Units`.
- `lagrange_host`: the `loop_host` role's waste and health units, `lagrange-health-units`, defaults.
