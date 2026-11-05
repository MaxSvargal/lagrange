## REMOVED Requirements

### Requirement: `testing/FR-305` — public functions are classified by compiler caller data

**Reason**: its S2 fails a documented own-package function, which
`platform/FR-145` turns into a report, and a MODIFIED block may not drop
or rename a scenario.
**Migration**: re-added under the same id below, with S2 reporting the
function as unused and no `own-package` or `product` row stored.

## ADDED Requirements

### Requirement: `testing/FR-305` — public functions are classified by compiler caller data, and only dead and test-only ones are stored

The surface step SHALL classify every public function from the compiler's
call data as dead, test-only, own-package, cross-package, product or
callback. The baseline SHALL hold only dead and test-only rows. An
own-package or product function SHALL NOT be stored as a row: one of an
internal module is not surface, and one of a public module that no other
package and no product names is reported as unused (`platform/FR-145`).
The rows that fail the step SHALL be judged from the tree alone: a row only
a product checkout contradicts SHALL be reported and SHALL NOT fail the
step, so one tree gets one verdict whatever an earlier run left on disk.

#### Scenario: an aliased call counts {#testing/FR-305/S1}
- **WHEN** another package calls a function only through an `alias`
- **THEN** the function is cross-package and has no baseline row

#### Scenario: an own-package function is reported, not stored {#testing/FR-305/S2}
- **WHEN** a documented public function of a public module is called only inside its package
- **THEN** the step reports it as unused, names its module, and writes no baseline row

#### Scenario: a behaviour callback is not dead {#testing/FR-305/S3}
- **WHEN** a function implements a behaviour listed in `callbacks:` and has no caller
- **THEN** it is a callback and has no baseline row

#### Scenario: a product checkout leaves the verdict alone {#testing/FR-305/S4}
- **WHEN** a product checkout starts calling a function the baseline holds as dead
- **THEN** the step passes, as it does with no checkout, and reports the row; a row naming a function the tree no longer defines still fails it
