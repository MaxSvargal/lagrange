## 0. Owner answers (2026-11-19)

- Axonn's owner approved speeding up the build path, building the backend while the design runs ("as soon as the brief with the plan is ready and the designers have started work"), and fixing the release that did not happen ("the application is not released ... What can be done about it?"). Then: "Yes, create everything and approve".

## 1. Engine

- [ ] 1.1 Write `engine/FR-607/S1`–`S4` red in `packages/lagrange_engine/test/lagrange/engine/flow/detached_child_test.exs`. Then add `detached`, `joins_at` and `forwards` to the flow DSL, with its verifier refusing a bad `joins_at` or `forwards`, and the runner's detached start, join, forwarding and cancel on the parent's end, by D1–D3. Verify S1–S4 and the existing flow tests. Oracle: putting `wait_run!` back in the detached path makes S1 time out.

## 2. Hosting

- [ ] 2.1 The `awaiting_capacity` phase in `Deployment.Phases`, the build phase's mapping of `no_capacity` and the `AwaitCapacity` retries with the deadline and the cancel, by D4 (`sandbox/FR-321`). Verify S1–S3 in `packages/lagrange_hosting/test/lagrange/hosting/deployments/await_capacity_test.exs`, with a placements double. Property: for all generated sequences of admit answers, the deployment completes if and only if room appears before the deadline, and it never leaves the serving version.
- [ ] 2.2 Remove the cap rule for sandboxes with no environment in `Reservation` (`sandbox/FR-322`). Verify S1–S2 in `packages/lagrange_hosting/test/lagrange/hosting/beam/browser_reservation_test.exs` and `gateway_admission_test.exs`. Property: for all generated readings, a browser's reservation equals a same-sized application's.
- [ ] 2.3 The `start_withdrawn` sweep beside `release_dead/0`, by D6 (`sandbox/FR-323`). Verify S1–S3 in `packages/lagrange_hosting/test/lagrange/hosting/stuck_starting_test.exs`. Oracle: dropping the request check makes S2 fail.

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.id_next sandbox --peek` and `engine --peek`, and confirm that the ids are still this change's. Then run `mix precommit`, `mix openspec.check` and `openspec validate take-the-waits-off-the-build-path --strict`. Verify that each exits 0.
  {no-behavior: gate runs; no logic}
