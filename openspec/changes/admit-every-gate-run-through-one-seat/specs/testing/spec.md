## REMOVED Requirements

### Requirement: `testing/FR-1277` - a gate run waiting for a seat is served in arrival order

**Reason**: arrival order was kept twice, in `Gatehouse.HeavyRun.Arrival` and its copy `Gatehouse.GateSlot.Arrival`; the one queue keeps it once.

**Migration**: `gates/FR-057`.
