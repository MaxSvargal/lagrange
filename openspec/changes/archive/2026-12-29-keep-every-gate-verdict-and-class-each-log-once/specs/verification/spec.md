## MODIFIED Requirements

### Requirement: `verification/FR-1179` - a test or gate VM halts at a memory ceiling

Every test VM bootstrapped through `Gatehouse.Tests.Recorder.attach/0`
(directly or through the test kit) and the VM of `mix gatehouse.run`
SHALL run one watchdog that samples the VM's total memory every 500 ms
and, when it passes the ceiling, SHALL print to stderr the ceiling, the
total, the command and directory the VM runs, its memory by kind
(processes, binary, ets) and its five largest processes, each with its
label (the current test), registered name, labelled caller or initial
call, and SHALL halt with status 137. The ceiling SHALL be
`GATEHOUSE_VM_CEILING` in MB when set, else the least of 8 GB, a
quarter of the machine's RAM and half of the seat's share, the least of the machine's RAM and each numeric `memory.high` or `memory.max` up the run's own control group, else 8 GB. A VM under its ceiling SHALL
run untouched. In a test VM every process spawned after the bootstrap
SHALL carry the step heap cap of `verification/FR-904`
(`GATEHOUSE_HEAP_CAP`, else 4 GB) with kill, so one runaway process is
killed and the VM goes on.

#### Scenario: a VM over its ceiling halts with the message {#verification/FR-1179/S1}
- **GIVEN** a VM whose watchdog ceiling is its current total plus 200 MB
- **WHEN** a process labelled `:runaway` builds a 480 MB list
- **THEN** the VM halts with status 137, and stderr names the total, the ceiling, `GATEHOUSE_VM_CEILING`, the memory by kind and `:runaway` among the largest processes

#### Scenario: a VM under its ceiling runs untouched {#verification/FR-1179/S2}
- **GIVEN** a VM with the default ceiling
- **WHEN** it runs for more than two samples
- **THEN** it exits 0 and prints nothing of the watchdog

#### Scenario: a runaway process is killed by the heap cap {#verification/FR-1179/S3}
- **GIVEN** a test VM's watchdog with `GATEHOUSE_HEAP_CAP=64`
- **WHEN** a process builds a list past 64 MB
- **THEN** that process exits `:killed`, the kill report says the maximum heap size was reached, and the VM goes on and exits 0

#### Scenario: the env var sets the ceiling {#verification/FR-1179/S4}
- **GIVEN** `GATEHOUSE_VM_CEILING=4096`, or no env var on machines of 36 GB, 16 GB and unknown RAM
- **WHEN** the ceiling is read
- **THEN** it is 4096 MB, or 8 GB, 4 GB and 8 GB; and with `GATEHOUSE_VM_CEILING=1` the watchdog's start halts the VM at once, naming the 1 MB ceiling

#### Scenario: the test bootstrap and the gate runner start it {#verification/FR-1179/S5}
- **GIVEN** a package suite started through `Gatehouse.Tests.Recorder.attach/0`, and `mix gatehouse.run` in a VM with `GATEHOUSE_VM_CEILING=1`
- **WHEN** each starts
- **THEN** the suite's VM has the watchdog and the default heap cap with kill, and the gate runner halts with the ceiling message before it reads its arguments

#### Scenario: the ceiling follows the seat's share {#verification/FR-1179/S6}
- **GIVEN** no `GATEHOUSE_VM_CEILING`, a machine of 64 GB and a run slice whose `memory.max` is 8 GB
- **WHEN** the ceiling is read
- **THEN** it is 4 GB, half of the slice's 8 GB
