## ADDED Requirements

### Requirement: `testing/FR-305` — public functions are classified by compiler caller data

The surface step SHALL classify every public function from the compiler's
call data as dead, test-only, own-package, cross-package, product or
callback. The baseline SHALL hold only dead, test-only and product rows and
the own-package rows it held when this requirement landed; any other
documented own-package function SHALL be hidden from the documented API, or
the step SHALL fail naming it. A product row SHALL keep its class when no
product checkout is present, reported as unverified.

#### Scenario: an aliased call counts {#testing/FR-305/S1}
- **WHEN** another package calls a function only through an `alias`
- **THEN** the function is cross-package and has no baseline row

#### Scenario: an own-package function must be hidden {#testing/FR-305/S2}
- **WHEN** a documented public function is called only inside its package
- **THEN** the step fails naming it and suggesting `@doc false`

#### Scenario: a behaviour callback is not dead {#testing/FR-305/S3}
- **WHEN** a function implements a behaviour listed in `callbacks:` and has no caller
- **THEN** it is a callback and has no baseline row

### Requirement: `testing/FR-306` — a new uncalled public function fails at the commit that adds it

The pre-commit gate SHALL fail on an added public function with no caller
in library code outside its module unless it implements a callback, is
hidden from the documented API, or is named in the package's usage rules,
and SHALL fail on an added zero-arity function returning a bare module
attribute that only tests call, each with a fix hint.

#### Scenario: an uncalled new function fails {#testing/FR-306/S1}
- **WHEN** a diff adds `def thresholds, do: @thresholds` called only from a test
- **THEN** precommit fails naming the function and the hint

#### Scenario: a called new function passes {#testing/FR-306/S2}
- **WHEN** the same diff adds a caller in another module's `lib/` code
- **THEN** the rule passes

#### Scenario: existing code is not judged {#testing/FR-306/S3}
- **WHEN** a diff touches a file with an old uncalled public function and adds none
- **THEN** the rule passes
