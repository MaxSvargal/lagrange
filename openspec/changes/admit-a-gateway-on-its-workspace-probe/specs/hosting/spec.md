## ADDED Requirements

### Requirement: `sandbox/FR-1591` - gateway admission returns the workspace probe's verdict

`Lagrange.Hosting.Beam.Admission.register/1` and `admit/1` for a remote
gateway SHALL, once its conformance passes, open its link and await the
workspace probe of `sandbox/FR-345` before they return. The gateway SHALL
be marked available, and the call SHALL return `{:ok, gateway}`, only when
the probe passed. A failed probe SHALL return
`{:error, {:workspace_probe_failed, step, reason}}`, and a probe that has
not finished within its timeout SHALL return
`{:error, {:workspace_probe_failed, :timeout, seconds}}`; either way the
gateway SHALL stay unavailable with reason `probe_failed` and placement
SHALL never choose it.

#### Scenario: a failing probe makes registration fail {#sandbox/FR-1591/S1}
- **GIVEN** a stand-in conformance that passes and a stand-in probe that returns `{:error, {:provision, {:error, :enoent}}}`
- **WHEN** `Admission.register/1` runs for a remote gateway
- **THEN** it returns `{:error, {:workspace_probe_failed, :provision, {:error, :enoent}}}`, the row is unavailable with `probe_failed`, and the row was never available

#### Scenario: a passing probe makes the gateway available {#sandbox/FR-1591/S2}
- **GIVEN** a stand-in conformance and probe that both pass
- **WHEN** `Admission.register/1` runs
- **THEN** it returns `{:ok, gateway}` with the gateway available, after the probe ran

#### Scenario: a probe that does not finish times out {#sandbox/FR-1591/S3}
- **GIVEN** a stand-in probe that never answers and a probe timeout of 1 s
- **WHEN** `Admission.register/1` runs
- **THEN** it returns `{:error, {:workspace_probe_failed, :timeout, 1}}` and the row is unavailable
