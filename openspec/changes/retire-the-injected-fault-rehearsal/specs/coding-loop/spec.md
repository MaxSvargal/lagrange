## REMOVED Requirements

### Requirement: `coding-loop/FR-888` - a fault rehearsal proves each recovery with no hand step

**Reason**: the fault rehearsal is temporary (owner decision of 2026-11-25) and its exit criterion held; a person accepted the retirement item.

**Migration**: `metrics --autonomy` of `coding-loop/FR-887` shows the same recoveries as vitals; the plain rehearsal of one turn stays.

### Requirement: `coding-loop/FR-889` - the fault rehearsal runs each night and its result is a row

**Reason**: the job it runs is removed with `coding-loop/FR-888`.

**Migration**: none; the nightly unit keeps its own step.

### Requirement: `coding-loop/FR-895` - when the rehearsal's exit criterion holds the loop proposes its retirement and never retires it

**Reason**: the retirement it proposes is done by this change; there is nothing left to propose.

**Migration**: none.
