## 1. Audit

- [x] 1.1 The `deps.audit` step with `deps.accepted`. Verify: tests keyed `testing/FR-297/S1`, `S2`; oracle: the unaccepted advisory id in the output.
  - Decided 2026-10-29: `Gatehouse.DepsAudit` runs `mix hex.audit` and `mix deps.audit --format json` as subprocesses at the root (`mix deps.audit` stops the VM on a finding) and reads mix_audit's JSON line; the pure `report/4` takes both outputs, so the tests stub them.
  - Decided 2026-10-29: a `deps.accepted` row is `<advisory id or CVE> <package> <reason>` or `retired <package> <reason>`; a CVE row matches the GHSA advisory that names it. Accepted ids reach Hex 2.5's own advisory check through `HEX_IGNORE_ADVISORIES` and `HEX_IGNORE_RETIREMENTS`, so an accepted advisory does not fail `mix hex.audit` there. A row without a reason fails.
  - Decided 2026-10-29: "the in-range version that clears it" is named as the advisory's first patched versions plus `mix deps.update <package>`; the step does not resolve the mix.exs requirement, which would need the Hex registry.
  - Decided 2026-10-29: an unreachable feed, or a project without mix_audit, is reported, not failed (design Risks).
  - Decided 2026-10-29: Lagrange's `deps.accepted` has no rows. hackney is in no Lagrange, axonn or Reelsberry `mix.lock` (only an optional dependency of swoosh), so the four hackney rows would be stale here; the step reports such a row as matching nothing locked.
  - Decided 2026-10-29: the step is the built-in `Gatehouse.Steps.step(:"deps.audit")`, outside the defaults, guarding `:security`, and Lagrange's `prepush` lists it after `sobelow`.
  - Fault injected: dropping the advisory id from the failing line fails S1.
- [x] 1.2 The SBOM release step. Verify: a release build leaves a `bom.json` listing every locked package.
  - Decided 2026-10-29: the step is `write_sbom` in `release.sh`, the release helper every product builds through: after `mix release` it runs `mix sbom.cyclonedx --no-enhance-metadata --no-vulnerabilities` (`--recurse` in an umbrella) into the release directory, so the build makes no hex.pm or OSV call. A product without the `sbom` dependency, or a failed SBOM, builds without `bom.json` and says so. `lagrange_host` depends on `sbom` (all environments, `runtime: false`), so the task exists in a `--only prod` build of a product that depends on it.
  - Decided 2026-10-29: verified by `release.sh sbom DIR` on a project locked against the workspace (`test/release_sbom_test.exs`): every package in its `mix.lock` is a component of `bom.json`. The demo rehearsal (`deployment/FR-083/S1`) still builds without `sbom`.
- [x] 1.3 Gatehouse usage rules and CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
