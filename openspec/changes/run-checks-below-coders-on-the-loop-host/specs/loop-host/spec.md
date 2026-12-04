## ADDED Requirements

### Requirement: `loop-host/FR-1551` - checks run below coders on a loop host

The `loop_host` role SHALL write a checks slice whose CPU and IO weights are below the slice of the loop's run units, with a CPU quota of at most three quarters of the host's cores, and every gate, proof and heavy run on the host SHALL run in it at nice 10 or above. The slice of the run units SHALL carry the highest CPU weight of the loop's slices.

#### Scenario: the rendered slices order coders first {#loop-host/FR-1551/S1}
- **GIVEN** a host with 16 cores
- **WHEN** the role renders its slices
- **THEN** `lagrange-checks.slice`, `prepush.slice` and `heavy.slice` carry `CPUWeight=50` and the checks slice `CPUQuota=1200%`, and `lagrange-runs.slice` carries `CPUWeight=1000`
