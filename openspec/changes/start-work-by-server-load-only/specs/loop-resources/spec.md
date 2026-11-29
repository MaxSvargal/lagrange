## REMOVED Requirements

### Requirement: `coding-loop/FR-412` - a new turn waits while the machine's load is over a bound

**Reason**: the bound of `load_per_core` times the cores, and the start it grants a machine with no turn running, are replaced by the room rule of `coding-loop/FR-1922`.

**Migration**: none; the profile key `load_per_core` stays for the gate's route floor (`coding-loop/FR-723`).

### Requirement: `coding-loop/FR-413` - a running proof lowers the bound for new turns

**Reason**: the room rule of `coding-loop/FR-1922` has no halving; a proof shows in the load it reads.

**Migration**: none.
