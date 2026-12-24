## 1. Test kit (in Axonn's tree)

- [ ] 1.1 Add a test kit that starts a real sandbox and runs mix steps in it; verify `sandbox/FR-341/S1` can be graded; oracle: a cold step's output and exit status through the kit.

## 2. Warm node

- [ ] 2.1 Start the warm node on the first read-only step of a turn and stop it with the sandbox; verify `sandbox/FR-341/S1`; oracle: a second read-only step reuses the node and ends at least 1 s sooner than its cold run, with equal output and status.
- [ ] 2.2 Keep `test`, `compile`, `ash.codegen` and unknown tasks cold; verify `sandbox/FR-341/S2`; oracle: those steps start a fresh VM with a warm node running.
- [ ] 2.3 Fall back to a cold run when the node misses its health check or its code changed; verify `sandbox/FR-341/S3`; oracle: a killed node and a changed source file both give the cold run's output and status.

## 3. Measure

- [ ] 3.1 Measure a `check` warm against cold on one product and record it in `docs/agents/measurements.md`; verify the expected 8 to 10 s gain or record why not. {tier: standard}
