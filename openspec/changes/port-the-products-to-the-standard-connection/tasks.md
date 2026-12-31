## 1. Platform parts

- [x] 1.1 Move telemetry metrics to observability, and the health plug and export controller to web kit; verify `platform/FR-094/S1`, `S2` and `S3`; oracle: the export test passes as a member and is refused as a non-owner.
- [x] 1.2 Add the shape findings; verify `platform/FR-093/S1` and `S2`, and that the starter has none.

## 2. Reelsberry

- [x] 2.1 Upgrade Reelsberry with `mix lagrange.upgrade`, remove `axonn_app` from its dev and test config, and stub or tag each test the guard refuses; verify `mix prepush`, `mix lagrange.host.playbook --check` and `mix lagrange.doctor --env prod`.
- [x] 2.2 Replace its telemetry and export controller with the platform's, and mount health; verify its suite and `curl -f` on the health path in dev.
- [x] 2.3 Set Reelsberry's ceiling file to its final count; verify the count report; oracle: it holds at most the connection design's target, or a recorded reason for each key above it.
- [ ] 2.4 After the first deploy on both names, move `ops/caddy` `health_uri` to `/_lagrange/serving`; verify `curl -f` on that path through Caddy on the host. Then deploy with the old variables gone; verify `deployment/FR-123/S2` on the host and `mix lagrange.doctor --env prod`. {tier: standard}

## 3. Axonn connection

- [ ] 3.1 Run `mix lagrange.upgrade` from its pin, and fix its `mix openspec.ash.sync` finding; verify `mix precommit` and `mix lagrange.host.playbook --check`; oracle: the upgrader exits 0.
- [ ] 3.2 Confirm none of its children needs the repo or PubSub at start, move `Axonn.Application` to the platform child, delete its Hosting domain filter, and point `oban_queues` and `oban_config` callers at the public read; verify `a_release_holds_one_product_test` and `application_jobs_test`.
- [ ] 3.3 Replace the platform half of `config/runtime.exs` with the runtime call, and rename its variables per the connection's sort in config, `.env.example` and `ops/host/axonn.env.example`; verify `deployment/FR-122/S3` against its real inventory and the playbook check. {tier: standard}
- [ ] 3.4 Move its three test helpers to `start_platform/1`, delete its four moved hooks, and shrink `config/test.exs` to product facts; verify the full suite; oracle: run time is within 10% of the run before this task. {tier: standard}
- [ ] 3.5 Remove default-equal keys, move pipelines, sinks and participants to the definition, and record a reason for each key that stays; verify `mix prepush`.
- [ ] 3.6 Rename `Axonn.Builder` to `Axonn.Product`, and settle contexts path, agent doc, `Repo` `pool_size` and `Application` extras as moved or reasoned; verify `Wiring.findings/1` is empty.
- [ ] 3.7 Replace its telemetry, health and export controller with the platform's; verify its suite, including `tenancy/FR-031`.
- [ ] 3.8 Set its connection ceiling and run release checks; verify `mix prepush` and `mix lagrange.doctor --env prod`; oracle: the ceiling holds the measured count with its reasons.
- [ ] 3.9 Dry-run the playbook against Axonn's production inventory, and report the variable diff to its owner; verify the diff holds each renamed variable twice and no tenant variable changed. Both of Axonn's deploys wait for the owner's go-ahead.
  Decision: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: go-ahead for both Axonn deploys once the dry run's diff holds each renamed variable twice and changes no tenant variable; a diff that changes a tenant variable stops the deploy for a person. Reason: the check proves the deploy only renames, so it cannot break a tenant.

## 4. Axonn cleanup

- [ ] 4.1 Commit the deletions in D4 that need only a commit; verify `mix prepush` in Axonn. Removing local `packages/axonn_*` waits for the user's yes.
  Decision: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: yes, remove the local `packages/axonn_*` once `mix prepush` in Axonn passes without them. Reason: they duplicate the platform packages Axonn now uses, and git keeps them.
- [ ] 4.2 Ask the owner to check production rows for old worker names, then delete each shim the check clears; verify the Oban suite and a recorded answer.
- [ ] 4.3 Compare the 19 diverged doc copies and 8 duplicate ADRs, then link or delete each; verify `mix openspec.check` and a recorded table.
- [ ] 4.4 Read the likely restated specs in D5, and keep, delete or link each requirement; verify `mix openspec.check` in Axonn; oracle: each deleted requirement names the platform id that holds it.
- [ ] 4.5 Update Axonn's specs that name a renamed variable or a removed function, such as `axonn-deployment`; verify `mix openspec.check` in Axonn.
- [ ] 4.6 After both products have deployed, retire each `ops/baselines/old_names.tsv` row whose reason names this change as its owner, in Lagrange; verify `old_names_rows` and `old_names_window`; oracle: no window row is left before 2027-01-31, or the date is moved in a change that says why. (Moved from 2026-12-31 on 2026-12-31: Axonn has not taken the platform's names yet, tasks 3.1 to 3.9 are open and both of its deploys wait for the owner, so dropping the old names now would end its passkey cookies and its serving path.)
- [ ] 4.7 Once neither product's helpers call them, delete the `product` rows of `Lagrange.Engine.Config.queues/0`, `Lagrange.Platform.Release.Template.build/3`, `Lagrange.Platform.Release.Template.files/0`, `Lagrange.Engine.Supervisor.start_link/1`, `Lagrange.Platform.Supervisor.start_link/1`, `Lagrange.Tracing.enabled?/0` and `Lagrange.Tracing.last_export/0` from their `surface.baseline`, because `Gatehouse.PackageSurface.classes/2` keeps a recorded `product` row until someone removes it, then rewrite those baselines; `LagrangeTestKit.Database.mix_build/3` stays; verify `mix gatehouse.surface`; oracle: a search of both products finds no caller of the seven, and no baseline classes one of them `product`.
