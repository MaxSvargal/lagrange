## ADDED Requirements

Reason (`testing/FR-931`): a package-level removal date is invisible to
the deprecation report today.

### Requirement: `testing/FR-947` — a package's removal date is reported

The deprecation report SHALL read each package's `mix.exs` description. It
SHALL report a package described as deprecated or as a compatibility
package when its `Removed after YYYY-MM-DD.` date has passed or is missing,
the same way it reports a `@deprecated` message.

#### Scenario: a compatibility package with no date {#testing/FR-947/S1}
- **WHEN** a package's description starts with `Compatibility package:` and names no date
- **THEN** the report names the package and says it has no removal date

#### Scenario: a package past its date {#testing/FR-947/S2}
- **WHEN** a package's description says `Removed after 2026-12-31.` and today is 2027-01-02
- **THEN** the report names the package and the date
