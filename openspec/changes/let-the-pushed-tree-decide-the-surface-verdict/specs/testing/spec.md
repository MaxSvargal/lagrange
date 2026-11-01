## MODIFIED Requirements

### Requirement: `testing/FR-305` — public functions are classified by compiler caller data

The surface step SHALL classify every public function from the compiler's
call data as dead, test-only, own-package, cross-package, product or
callback. The baseline SHALL hold only dead, test-only and product rows and
the own-package rows it held when this requirement landed; any other
documented own-package function SHALL be hidden from the documented API, or
the step SHALL fail naming it. A product row SHALL keep its class when no
product checkout is present, reported as unverified. The rows that fail the
step SHALL be judged from the tree alone: a row only a product checkout
contradicts SHALL be reported and SHALL NOT fail the step, so one tree gets one
verdict whatever an earlier run left on disk.

#### Scenario: an aliased call counts {#testing/FR-305/S1}
- **WHEN** another package calls a function only through an `alias`
- **THEN** the function is cross-package and has no baseline row

#### Scenario: an own-package function must be hidden {#testing/FR-305/S2}
- **WHEN** a documented public function is called only inside its package
- **THEN** the step fails naming it and suggesting `@doc false`

#### Scenario: a behaviour callback is not dead {#testing/FR-305/S3}
- **WHEN** a function implements a behaviour listed in `callbacks:` and has no caller
- **THEN** it is a callback and has no baseline row

#### Scenario: a product checkout leaves the verdict alone {#testing/FR-305/S4}
- **WHEN** a product checkout starts calling a function the baseline holds as dead, and stops calling one it holds as product
- **THEN** the step passes, as it does with no checkout, and reports both rows; a row naming a function the tree no longer defines still fails it
