## REMOVED Requirements

### Requirement: `coding-loop/FR-266` - landing rehearses every change whose rehearsal is missing or stale

**Reason**: the landing no longer rehearses (`coding-loop/FR-1968`); a stale record no longer gates anything.
**Migration**: none: a person runs `mix lagrange.loop rehearse --stale` when they want fresh records.

### Requirement: `coding-loop/FR-288` - the finish rehearses once per tree

**Reason**: the finish no longer rehearses (`coding-loop/FR-1968`).
**Migration**: none.

### Requirement: `coding-loop/FR-360` - the rehearsal step's scope comes from its arguments

**Reason**: the `loop.rehearsal` step is deleted (`coding-loop/FR-1968`), so its scope has no subject.
**Migration**: none.

### Requirement: `coding-loop/FR-252` - the finish rehearses a loop change itself

**Reason**: the finish no longer rehearses a loop change (`coding-loop/FR-1968`); a finish gate holds no rehearsal step to fail.
**Migration**: none: `mix lagrange.loop rehearse CHANGE` stays a person's command.
