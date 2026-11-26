## 1. Renew

- [ ] 1.1 Add `Lagrange.Platform.JobKeeper`: each minute it renews the executing jobs this node's queues run, within two hours of first seeing each, and start it after Oban in `Lagrange.Platform`. Verify: `mix test test/lagrange/platform/job_keeper_test.exs` in `packages/lagrange_kernel` grades platform/FR-338/S1 and S2. Oracle: without the renewal the job older than ten minutes is rescued. {tokens: 40000}
- [ ] 1.2 Set the Lifeline window to ten minutes in `Lagrange.Platform.oban_config/2`. Verify: the same file grades platform/FR-338/S3. {tokens: 10000}
- [ ] 1.3 Say both in `packages/lagrange_kernel/CHANGELOG.md`. Verify: the entry names platform/FR-338. {no-behavior: docs}

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`. Verify it reports nothing about this change. {no-behavior: gate runs}
