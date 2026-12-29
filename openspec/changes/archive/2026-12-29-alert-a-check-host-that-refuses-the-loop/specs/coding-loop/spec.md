## ADDED Requirements

### Requirement: `coding-loop/FR-2169` - a check host that keeps refusing the loop raises an alert to the orchestrator and the person

The loop host's collector SHALL probe each check host of
`LAGRANGE_MIX_HOST` once per run over the loop's check-host key and write
`checkhost-HOST.txt` whole: the probe's UTC time, ssh's exit, the failure
class (`publickey` for "Permission denied (publickey)", `host-key` for a
changed or unknown host key, `timeout`, `unreachable` for exit 255 without
either, `other`, or `ok`), the time of the first failure of the current
streak and the count of consecutive failures. When the count reaches
`lagrange_health_checkhost_refusals` (3), the health pass SHALL raise
`checkhost:refused:HOST` naming the class, the first failure's time, the
count and the fix for the class (for `publickey`: authorize the loop's
fleet key on HOST or drop HOST from the loop row's `checks`), as an alert
item of `coding-loop/FR-1617` that is marked for the person channel at
once. A probe with exit 0 SHALL reset the count, and the next pass SHALL
resolve the item. A check host's probe failure SHALL never be reported as
`health:unread:HOST`.

#### Scenario: three publickey refusals raise the alert {#coding-loop/FR-2169/S1}
- **GIVEN** a stand-in ssh that prints "Permission denied (publickey)." and exits 255, and a check host `gate@130.0.0.1`
- **WHEN** the collector runs three times and the health pass runs after each
- **THEN** `checkhost-gate@130.0.0.1.txt` counts 1, 2, 3 with class `publickey`, the pass raises nothing after the first two, and after the third raises `checkhost:refused:gate@130.0.0.1` marked for the person channel, naming `publickey`, the first failure's time and the key fix

#### Scenario: a success clears the alert {#coding-loop/FR-2169/S2}
- **GIVEN** the state after S1 and a stand-in ssh that now exits 0
- **WHEN** the collector and the health pass run
- **THEN** the file says `ok` with count 0 and the item `checkhost:refused:gate@130.0.0.1` is resolved

#### Scenario: a refusing check host is not a units fault {#coding-loop/FR-2169/S3}
- **GIVEN** a collector directory holding `checkhost-gate@130.0.0.1.txt` with three failures and `unread-gate@130.0.0.1.txt`
- **WHEN** the health pass runs
- **THEN** it raises `checkhost:refused:gate@130.0.0.1` and no `health:unread:gate@130.0.0.1`
