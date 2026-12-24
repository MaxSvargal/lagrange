## 1. Actions

- [ ] 1.1 Write `routing/FR-067/S1` and `S2` first in `packages/lagrange_hosting/test/lagrange/hosting/site/actions_test.exs` with a fixture action and a stub connection; red today. Then add `packages/lagrange_hosting/lib/lagrange/hosting/site_action.ex` and `packages/lagrange_hosting/lib/lagrange/hosting/site/actions.ex` (design D1, D2). Verify the file passes. {tokens: 30000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/site/actions.ex -- the connection is looked up by direction across organizations: S2 fails with tenant B's connection used
  Oracle: an action logged without the kernel context passes S1's result and fails its masked-log assertion.

## 2. Hooks

- [ ] 2.1 Write `routing/FR-068/S1` and `S2` first in `packages/lagrange_hosting/test/lagrange/hosting/site/hooks_test.exs`; red today. Then add `packages/lagrange_hosting/lib/lagrange/hosting/site_hook.ex` and the `/_site/hooks/` dispatch in `packages/lagrange_hosting/lib/lagrange/hosting/site.ex` (design D3). Verify the file passes. {after: 1.1} {tokens: 25000} {tier: standard}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/site/hooks.ex -- `handle/2` is called when `verify/2` raises: S2 fails with the forged event handled

## 3. Events

- [ ] 3.1 Write `routing/FR-069/S1` and `S2` first in `packages/lagrange_hosting/test/lagrange/hosting/site/events_test.exs` with Oban in testing mode over an environment store; red today. Then add `packages/lagrange_hosting/lib/lagrange/hosting/site_event.ex`, the dispatcher, the outcomes table migration and the interim worker (design D4). Verify the file passes. {after: 1.1} {tokens: 35000}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/site/events.ex -- one job for all sinks: S2 fails because a failing sink blocks the other's delivery

## 4. Versions, suites, supervision

- [ ] 4.1 Write `routing/FR-070/S1` to `S3` first in `packages/lagrange_hosting/test/lagrange/hosting/site/points_test.exs`; red today. Then add the boot version check, the three suites under `packages/lagrange_hosting/lib/lagrange/hosting/site/suites/` (outside any `Mix.env() == :test` wrapper), and start each contribution under its extension's supervisor (design D5). Verify the file passes and each suite passes over its fixture. {after: 3.1} {tokens: 40000} {tier: standard}
  Fault-injection plan: packages/lagrange_hosting/lib/lagrange/hosting/site/events.ex -- sinks started under the hosting supervisor: S3 fails with the other sink's tree restarted too

## 5. Docs and gates

- [ ] 5.1 Name the three points and their suites in `packages/lagrange_hosting/usage-rules.md`. Verify `openspec validate let-a-product-add-site-actions-hooks-and-events --strict` exits 0. {no-behavior: documentation} {tokens: 5000} {tier: standard}
- [ ] 5.2 Run the lane gate and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tokens: 5000} {tier: standard}
