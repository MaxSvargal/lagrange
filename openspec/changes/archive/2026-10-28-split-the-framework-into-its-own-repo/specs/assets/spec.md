## MODIFIED Requirements

### Requirement: `assets/FR-001` — an object key is derived, never supplied

The location of an asset's bytes MUST be derived from the tenant that owns them
and the asset's own identity. A caller MUST NOT be able to supply, influence or
observe-then-reuse a key, and a derived key MUST NOT be able to name a location
outside its tenant's prefix.

Derivation MUST refuse rather than sanitise. A component that cannot be made
into a safe path segment is an error, and the error MUST name the **field**
that was unsafe and never the value — the discipline
`Lagrange.Storage.Filesystem` already states for `{:error, {:unsafe_storage_segment,
:tenant_ref}}`, for the same reason: the value is attacker-controlled and the
error is read by an operator.

Evidence: [2026-10-20-name-the-platform-contexts](../../changes/archive/2026-10-20-name-the-platform-contexts/specs/assets/spec.md).

#### Scenario: a key is confined to its tenant {#assets/FR-001/S1}
- **WHEN** an asset's storage location is derived
- **THEN** it falls under that tenant's prefix, and no input to the derivation
  can produce a location under another tenant's prefix or above the bucket root

#### Scenario: an unsafe component is refused, not repaired {#assets/FR-001/S2}
- **WHEN** a component of the derivation cannot be a safe path segment
- **THEN** derivation returns an error naming the field, no key is produced, and
  the offending value does not appear in the error
