## 1. Order

- [ ] 1.1 Group the tasks below by product and by the pin they need, and write the groups in this file under this task. Verify: each task below is named in one group. {no-behavior: a plan of adoptions} {tier: standard}

## 2. Moved from give-every-ratchet-an-owner-and-an-end

- [ ] 2.1 Take the pin in Reelsberry, and run the tool; verify `mix prepush`. (from give-every-ratchet-an-owner-and-an-end 3.1)
  Blocked: runs in the Reelsberry product checkout, outside this repository; a lane on Lagrange cannot take the pin there. The Reelsberry owner runs `mix gatehouse.debt.init` after bumping the pin.
- [ ] 2.2 Take the pin in Axonn, and run the tool; verify `mix prepush`. (from give-every-ratchet-an-owner-and-an-end 3.2)
  Blocked: runs in the Axonn product checkout, outside this repository; a lane on Lagrange cannot take the pin there. The Axonn owner runs `mix gatehouse.debt.init` after bumping the pin.

## 3. Moved from keep-two-rollback-targets

- [ ] 3.1 After 1.1, deploy Axonn with the new pin and read `previous` and `previous-2` in `lagrange-status` on its host. {no-behavior: reading the converged host} {tier: standard} (from keep-two-rollback-targets 1.2)

## 4. Moved from run-a-staging-instance-of-a-product

- [ ] 4.1 {host: axonn-prod} In Axonn: add the `axonnstage` row (index 2, `release: axonn`, the domains of the hand-installed site) to `ops/ansible/inventory/group_vars/all/products.yml`, write `{{ lagrange_product }}` for the literal `axonn` in the per-instance values of `product.yml`, and check `mix host.converge --instance axonnstage --check` names no `/opt/axonn/` or `/etc/axonn/` path. Then on axonn-prod as root: `ALTER DATABASE axonn_staging RENAME TO axonnstage_prod`, stop and disable `axonnstage.service`, remove the hand site file, its three admin-socket routes and TLS policy, `/usr/local/sbin/axonnstage-deploy` and `/etc/sudoers.d/axonnstage-deploy` (CLEANUP.md steps 1 and 2 without the database and account steps); then `mix host.converge --instance axonnstage` and `mix host.deploy --instance axonnstage`, reassign the old role's objects (`REASSIGN OWNED BY axonnstage TO axonnstage_app_migrator`), and remove `/opt/axonnstage/release*` once `https://stage.axonn.io` serves the new release. Verify: `mix host.status --instance axonnstage --json` names the deployed commit, `https://stage.axonn.io` answers 200 with its existing accounts, and `https://axonn.io` kept its unit start time. {no-behavior: a recorded run on a real host; graded by 1.1 and 3.1} {tokens: 20000} (from run-a-staging-instance-of-a-product 4.1)

## 5. Moved from freeze-the-platform-foundations

- [ ] 5.1 Hand Axonn the rekey of its 231 `packages/` rows as a change in its tree; verify Axonn's `mix openspec.check` passes after `--rekey`. (from freeze-the-platform-foundations 4.3)

## 6. Moved from seed-a-products-context-ranks

- [ ] 6.1 {person: person/001-run-mix-gatehouse-graph-seed-ranks.md} Run `mix gatehouse.graph --seed-ranks` in axonn and reelsberry and paste the ranks the owner accepts; verify `mix gatehouse.graph --check` passes in both. (from seed-a-products-context-ranks 2.2)
  Deferred: attended; runs in the Axonn and Reelsberry products.

## 7. Moved from deploy-a-products-main-after-its-green-landing

- [ ] 7.1 {no-behavior: a person step} Put a deploy key for the product's production host on the CI host for the loop account, then set Axonn's `land: [deploy: [host: "axonn-prod"]]` and converge 217. {tokens: 2000} {tier: standard} (from deploy-a-products-main-after-its-green-landing 2.1)

## 8. Moved from deploy-every-product-with-the-framework-scripts

- [ ] 8.1 After Axonn takes the pin and drops its scripts, run `mix host.deploy` and then `mix host.gateway` from the Axonn checkout. Verify that `readlink /opt/axonn/gateway/current` names the locked release, `lagrange-status` is all `ok`, and the tenants cluster logs no reserved-slot refusals. (from deploy-every-product-with-the-framework-scripts 8.1)
  {person: person/005-deploy-axonn-and-switch-its-gateway.md}

## 9. Moved from give-the-test-kits-engine-and-hosting-builders

- [ ] 9.1 Axonn: record `mix gatehouse.tier`'s internal reference count, then bump the pin. Delete `reuse_harness.ex`, `recorded_runs.ex`, `verdicts.ex`, `AgentRunsDispatcher` and its `config/test.exs` line. Delete the `invocation/1` and `run_tool_stage/3` copies in `generators/engine.ex`. Move `sandbox_sizing.ex`, `materialized_sandbox.ex` and the hosting generator helpers onto the kit, and drop the nine `:by_check` entries from its isolation glue. Retire `agents/FR-406` and `agents/FR-420`–`FR-422` through an Axonn change. Verify: the touched test modules pass, scoped. Oracle: `mix gatehouse.tier` counts fewer internal references, and `git grep -nE "Executor\.(Recording|Key)|Evals\.Replay|Check\.Verdict|Beam\.Slice|StageHarness" apps/*/test` is empty. {tokens: 100000} (from give-the-test-kits-engine-and-hosting-builders 7.1)
  Parked 2026-11-22: Axonn c56be4627 pins c75688f9c and moves the engine generators, `expire_release_retry/1`, `slice/2`, the sandbox start and `ReuseHarness.run_stage/4` onto the kits, and drops the nine `:by_check` glue entries. The internal count went 246 to 245. Left: `verdicts.ex` (the kit's `follow/3` returns the run, not the decision that about 30 assertions match), `AgentRunsDispatcher` (`Lagrange.Engine.Port.Conformance` still requires `dispatcher:`), and `recorded_runs.ex` and `reuse_harness.ex`, which tests of `agents/FR-404`-`FR-408` and the golden set still use. The operator chose on 2026-11-22 to retire only what this suite proves; Axonn's draft `retire-the-copied-engine-test-harness` retires `agents/FR-420` and `FR-421` once `engine/FR-614` also proves their `S2`-`S4`.

## 10. Moved from headless-platform-routes

- [ ] 10.1 Take the pin, pass its layouts and overrides, and leave out what it doesn't use; verify its suite, and open sign-in and the kept pages in a browser in both themes. (from headless-platform-routes 2.1)

## 11. Moved from lagrange-hosting-owns-its-gateway

- [ ] 11.1 After Axonn takes the pin, `mix host.deploy` and `mix host.gateway` from the Axonn checkout; verify the deploy log shows the hosting steps, `readlink /opt/axonn/gateway/current` names the locked release, and `lagrange-status` is all `ok`. (from lagrange-hosting-owns-its-gateway 5.1)
  {person: person/006-deploy-axonn-and-read-the-hosting-steps.md}

## 12. Moved from let-extensions-contribute-routes-and-setup

- [ ] 12.1 Axonn deletes the files proposal.md lists and declares its own seeds in its extension's `setup_steps/0`. Verify that Axonn's suites are green and that the staging `setup:` log lists the same step names as before. (from let-extensions-contribute-routes-and-setup 7.1)

## 13. Moved from send-a-content-security-policy-from-the-shell

- [ ] 13.1 {person: person/002-in-a-scratch-lagrange-worktree-at.md} In a scratch Lagrange worktree at each product's pinned commit, apply this change's library commits, point the product at it by `LAGRANGE_PATH` in a scratch worktree of the product, run its browser suite (Axonn) or web suite (Reelsberry, which has no browser suite), open its sign-in, settings and (Axonn) Studio pages, and record every `Refused to` console message. Write the `csp:` entries that clear Axonn's into the `CHANGELOG.md` entry of 2.1. Verify: with those entries, the same run logs no violation; Reelsberry's sign-in and account pages log none with no entry. Oracle: none, no Lagrange behaviour changes in this task. (from send-a-content-security-policy-from-the-shell 3.1)
  Not ticked: Axonn's run with its entries still logs one refusal, from its own test (`design_frame_test.exs:1040`). Entries and counts are in design.md, Follow-up from task 3.1; the kit's toggle handlers are SCR-002.

## 14. Moved from switch-the-gateway-the-release-locks

- [ ] 14.1 After Axonn takes the pin and drops its ex_sandbox override, `mix host.deploy`; verify the deploy log shows `gateway-upgrade` switching to the release's locked gateway (`1.13.0-b8584726f755` on main as of 2026-11-22), the gateway journal shows the recovery batches, and `mix host.status` reports `gateway ok ... runs` that same id. (from switch-the-gateway-the-release-locks 7.1)

## 15. Moved from take-the-organization-pages-into-the-product

- [ ] 15.1 Bump Axonn's and Reelsberry's Lagrange pins, call `SessionBinding` from their pages and drop `except:`; verify each product compiles with `--warnings-as-errors` and its organization, invitation and export tests pass. (from take-the-organization-pages-into-the-product 3.1)

## 16. Moved from tell-a-caller-when-its-signal-missed-the-run

- [ ] 16.1 {person: person/003-treat-error-refused-reason-run-finished.md} treat `{:error, %Refused{reason: :run_finished}}` as normal in `apps/axonn/lib/axonn/design/request.ex:190-199`, and point `AxonnWeb.Api.Refusal` at `Lagrange.Engine.Port.AgentRuns.Refused`. Verify with Axonn's own suite and `mix lagrange.canary`. (from tell-a-caller-when-its-signal-missed-the-run 2.2)
  Deferred: attended task in the Axonn product, outside this lane.
  Recommended: the Axonn owner makes this edit in Axonn's next change; nothing in Lagrange waits on it.

## 17. Moved from check-ui-reachability-on-the-platform

- [ ] 17.1 {needs: person} {no-behavior: a product's adoption} After landing, RESHER writes the `source_rules:` lines, turns its baselined findings into `debt` rows, and deletes `ResherGates.UiReachability`, `ResherGates.BeamCalls` and `mix resher.ui.reachability`. {tier: mechanical} (from check-ui-reachability-on-the-platform 3.3)

## 18. Moved from declare-a-products-lagrange-deps-in-one-call

- [ ] 18.1 Reelsberry: run `mix lagrange_kernel.upgrade`, delete the `igniter` line at `apps/reelsberry/mix.exs:37` and every hand `env: Mix.env()` on a Lagrange package, then `mix deps.get`. Verify `Lagrange.Product.Wiring.findings/1` names nothing for `mix.exs` files, `mix precommit` exits 0, `MIX_ENV=test mix compile` exits 0 after a dev-only fetch into an empty `deps`, and `mix.lock` holds `ex_sandbox` v1.13.0 or later with no product `mix.exs` line naming it. {no-behavior: product adoption graded by FR-318 and FR-319} {tokens: 25000} {tier: standard} (from declare-a-products-lagrange-deps-in-one-call 4.1)
- [ ] 18.2 After 4.1, Axonn: the same, deleting the four `@lagrange` attributes, the literal root pin at `axonn@3c750c545:mix.exs:61-66` (rewritten to `lagrange_source/1`), the `igniter` glue at `axonn@3c750c545:apps/axonn/mix.exs:64-65`, and the 22 hand `env: Mix.env()` lines. Verify the same checks. {no-behavior: product adoption graded by FR-318 and FR-319} {tokens: 30000} {tier: standard} (from declare-a-products-lagrange-deps-in-one-call 4.2)
- [ ] 18.3 {person: person/004-file-the-transitive-deps-issue-with-usage-rules.md} The owner files the issue text of that file with the `usage_rules` authors and adds its link under design D6. Verify the link is in `design.md`. {no-behavior: an upstream issue; no code} {tokens: 3000} {tier: standard} (from declare-a-products-lagrange-deps-in-one-call 4.3)

## 19. Moved from run-a-staging-instance-of-a-tenant-product

- [ ] 19.1 {host: axonn-prod} In Axonn add the `reelsberrystage` row (index 3, `release: reelsberry`, domains `stage.reelsberry.com`, extensions `lagrange_storage`) to `lagrange_tenants` and converge the host. In Reelsberry set `lagrange_instances: [reelsberrystage]` and `{{ lagrange_product }}` for its per-instance literals, then `mix host.converge --instance reelsberrystage` and `mix host.deploy --instance reelsberrystage`. Verify: `https://stage.reelsberry.com` answers 200 and `https://reelsberry.com` kept its unit start time. {no-behavior: a recorded run on a real host; graded by 1.1, 1.2 and 2.1} {tokens: 15000} {tier: standard} (from run-a-staging-instance-of-a-tenant-product 3.1)

## 20. Moved from split-the-machine-global-files-by-the-lane-table

- [ ] 20.1 {no-behavior: product follow-up} After the pin carrying 1.2 lands in Axonn, open the Axonn task that deletes `Ops.Lanes.machine_global_lanes/2` and its tests. Verify the Axonn change names this change. {tokens: 5000} {tier: standard} (from split-the-machine-global-files-by-the-lane-table 2.1)

## 21. Moved from stop-the-environment-faults-that-eat-agent-sessions

- [ ] 21.1 Package test configs reach a socket `PGHOST` with the OS user, as the product's own config does (`packages/dated_records/config/test.exs` and `packages/_template` in RESHER). {tier: deep} (from stop-the-environment-faults-that-eat-agent-sessions 1.6)

## 22. Moved from hand-running-sandboxes-to-a-new-gateway

- [ ] 22.1 At the next gateway switch, read the step's `moved M of N` line and `deploys.log`; verify the count matches `running_sandboxes` before the switch. (from hand-running-sandboxes-to-a-new-gateway 3.1)

## 23. Moved from land-a-batch-in-one-command

- [ ] 23.1 {no-behavior: measurement} After 5.1, run the two RESHER checks cold and warm in a merged tree and record their seconds as `MEASURED <date>` in `docs/agents/measurements.md`; set the `cap_seconds` of RESHER's declaration from them. (from land-a-batch-in-one-command 5.2)

## 24. Moved from default-the-framework-rows-of-a-product-gate

- [ ] 24.1 Reelsberry: add `LagrangeGen.GateDefaults` to `extensions:` and delete `upstream:` at `.gatehouse.exs:52`. Verify `mix precommit` exits 0 with the same step verdicts as before. {no-behavior: product adoption graded by FR-067} {tokens: 10000} {tier: standard} (from default-the-framework-rows-of-a-product-gate 3.1)
- [ ] 24.2 Axonn: the same, deleting `.gatehouse.exs:1`, the `exclude:` at `:129-131`, the `http:`, `stages:` and `hygiene: [rows:]` rows, `owner:` down to `[key: :axonn_owner]`, and `upstream:` at `:178`. Verify `mix precommit` exits 0 with the same step verdicts, and `mix gatehouse.config source_rules.owner.module --explain` names the extension. {no-behavior: product adoption graded by FR-067} {tokens: 15000} {tier: standard} (from default-the-framework-rows-of-a-product-gate 3.2)

## 25. Moved from finish-the-extension-surface-for-products

- [ ] 25.1 Axonn: run `mix lagrange_kernel.upgrade` and read the contributed-child findings. In one commit, do three things. First, list `LagrangeWeb.Extension` and `LagrangeAdminWeb.Extension` in `apps/axonn/lib/axonn/product.ex`. Second, delete the children, the `load_calculations()` call, the internal endpoint's `guarded/2` call and the departures the findings name (proposal, Impact). Third, delete the four operator mix tasks and point `docs/` at `mix lagrange.op`. Verify the Axonn suites the touched files map to, a dev boot that serves `/api/v1/open_api`, and `mix lagrange.op operators.backfill_studio_accounts`. Oracle: the upgrade prints no contributed-child finding. {tokens: 60000} (from finish-the-extension-surface-for-products 4.1)
- [ ] 25.2 Reelsberry: run `mix lagrange_kernel.upgrade`. In one commit, list `LagrangeWeb.Extension` in `apps/reelsberry/lib/reelsberry/product.ex` and delete the throttle counter and identity announcement from `apps/reelsberry_web/lib/reelsberry_web/application.ex`. Reelsberry serves `/api/v1` behind bearer tokens (design D7). Verify the `reelsberry_web` suite, a dev boot that signs in, and `/api/v1/open_api` on that boot. Oracle: the upgrade prints no contributed-child finding. {tokens: 25000} (from finish-the-extension-surface-for-products 4.2)

## 26. Moved from hear-every-refused-signal-and-run-its-listeners

- [ ] 26.1 Run Axonn's and Reelsberry's flow suites read-only against the change and list tests that fail because a listener now runs; verify the list is recorded in this task; oracle: none, it is a survey. (from hear-every-refused-signal-and-run-its-listeners 2.2)

## 27. Moved from put-the-outbox-on-oban

- [ ] 27.1 Take the pin in Reelsberry, then Axonn, and run their effect tests. Verify `mix prepush` in each. (from put-the-outbox-on-oban 3.1)
