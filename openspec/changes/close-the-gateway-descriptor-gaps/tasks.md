## 1. A killed forward and the resolver in ex_sandbox (landed in ex_sandbox 827dbad on `sandbox-gateway`)

- [x] 1.1 Close an adopted descriptor when its port goes down by any route, so a killed relay or acceptor returns it (`deployment/FR-214` S2). Done in ex_sandbox 827dbad. A keeper process owns each adopted descriptor and closes it on the port's DOWN.
      Fault-injection: ex_sandbox 1992371 -- the kill tests committed before the keeper, run against the code that let a killed owner keep its descriptor
      Caught-by: ex_sandbox test/egress/adopted_descriptor_test.exs -- a relay killed mid-forward gives its upstream descriptor back and the tenant sees the close
- [x] 1.2 Give the egress resolver's receive loop the accept loop's `AcceptBackoff` (`deployment/FR-214` S4). Done in ex_sandbox 827dbad.
      Fault-injection: none recorded; no ex_sandbox test grades the resolver at `:emfile`, and 1.3 adds one
- [ ] 1.3 Add an ex_sandbox test that exhausts the gateway's descriptors, sends a name query, and asserts the resolver stays alive and answers once a descriptor frees (`deployment/FR-214` S4). Done when the test fails with 827dbad's backoff removed from the resolver loop and passes with it.
- [x] 1.4 Pin ex_sandbox 827dbad, or the ref that carries 1.3, in every Lagrange package that declares it. Verify that `mix precommit` passes and that `packages/lagrange_hosting/mix.exs` names the ref.
      Already met on the base: `lagrange_browser`, `lagrange_hosting` and `lagrange_model_access` pin tag `v1.14.1` (51e8f92 in `mix.lock`), and `git merge-base --is-ancestor 827dbad 51e8f92` holds in ex_sandbox. No pin moved; `mix precommit` is left to the orchestrator's run.

## 2. Descriptor headroom (in its own change, `watch-the-gateways-descriptors`, on Lagrange `lane/gw-headroom`)

- [ ] 2.1 Land `watch-the-gateways-descriptors`, which states and grades `deployment/FR-213`. This change specifies nothing of it. Done when that change is on `main` and `mix host.probe` on the host lists the gateway's descriptor item, which task 8.3 reads.

## 3. The platform owns its dependencies (`forbid-restating-lagrange-deps` on Lagrange `lane/upgrade-shared-pins`, then the products; the wider encapsulation is `encapsulate-the-sandbox-libraries` on `lane/encapsulate-sandbox`)

- [ ] 3.1 Land `forbid-restating-lagrange-deps`, which states and grades `platform/FR-105`. Done when that change is on `main`.
- [ ] 3.2 Remove the ex_sandbox and muontrap lines from Axonn's `apps/axonn/mix.exs` and Reelsberry's `apps/reelsberry/mix.exs` on each `lane/no-platform-pins`. Verify that each product's `mix deps.get` and `mix precommit` pass, and that `mix deps.tree` shows ex_sandbox at the platform's ref.

## 4. The gateway host's ruleset

- [x] 4.1 Move `iif lo accept` above the conntrack rules in `lagrange_hosting`'s `roles/gateway/files/nftables.conf` (`deployment/FR-215` S2). Verify with a new `packages/lagrange_hosting/test/lagrange/hosting/gateway_ruleset_test.exs` that fails on the current order.
      Fault-injection: packages/lagrange_hosting/priv/ansible/roles/gateway/files/nftables.conf -- `iif lo accept` back below `ct state invalid drop`, the order before this change
      Caught-by: packages/lagrange_hosting/test/lagrange/hosting/gateway_ruleset_test.exs:21 -- "loopback is accepted ahead of the conntrack rules"
- [ ] 4.2 Key `packages/lagrange_host/test/firewall_rule_order_test.exs` to `deployment/FR-215` S1 when the change archives. Verify that `mix openspec.check` reports the scenario linked.

## 5. The release slot's descriptor limit

- [x] 5.1 Set `LimitNOFILE=65536` in `lagrange_host`'s `roles/platform/templates/product@.service.j2` (`deployment/FR-216` S1). Verify with a new `packages/lagrange_host/test/slot_unit_limits_test.exs` that renders the unit.
      Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/templates/product@.service.j2 -- the unit without its `LimitNOFILE=65536` line, as before this change
      Caught-by: packages/lagrange_host/test/slot_unit_limits_test.exs:33 -- "the slot unit's service section sets a descriptor limit of 65536"
- [x] 5.2 Read a running slot's limits in the cohost Molecule verify (`deployment/FR-216` S2). Verify that the scenario's verify step passes and fails when the line is removed.
      The cohost nodes run with the `Limit` lines of the role's rendered `product@.service.j2` as a runtime drop-in, and the verify reads `/proc/<pid>/limits` of each. Not yet run: the orchestrator runs the scenario and the injection below.
      Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/templates/product@.service.j2 -- the unit without its `LimitNOFILE=65536` line
      Caught-by: packages/lagrange_host/priv/ansible/molecule/cohost/verify.yml -- "A running slot has the unit's descriptor limit, soft and hard", through packages/lagrange_host/test/host_cohost_molecule_test.exs

## 6. Stale epmd names

- [x] 6.1 Add the `platform` role task that joins `epmd -names` with the slots' listening dist ports and runs `ss -K` on each stale registration, reporting `changed` only for a removal (`deployment/FR-217`). Verify with a new `packages/lagrange_host/test/epmd_stale_names_test.exs` over recorded `epmd -names` and `ss` output for S1 to S3.
      Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/files/product-epmd-names -- `and peer not in clients` dropped from the orphan filter, so a serving node's epmd connection is destroyed too
      Caught-by: packages/lagrange_host/test/epmd_stale_names_test.exs:212 -- "a serving node's name and connection are left alone"
      Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/files/product-epmd-names -- `if at not in listening` became `if True`, so every name reads as stale
      Caught-by: packages/lagrange_host/test/epmd_stale_names_test.exs:236 -- "every name has a listener, so nothing is destroyed or printed"
      Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/tasks/epmd_names.yml -- `changed_when` became `true`
      Caught-by: packages/lagrange_host/test/epmd_stale_names_test.exs:254 -- "the role's task reports unchanged"
      Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/files/product-epmd-names -- `and loopback(peer)` dropped from the orphan filter, so a registration from another namespace or host is destroyed
      Caught-by: packages/lagrange_host/test/epmd_stale_names_test.exs:221 -- "a connection from off loopback is left alone while the loopback orphan goes"
- [x] 6.2 Report the stale names without killing anything on a kernel without socket destroy support. Verify with a case in `epmd_stale_names_test.exs`.
      Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/files/product-epmd-names -- `destroy_supported` returned `True` whatever the kernel config says
      Caught-by: packages/lagrange_host/test/epmd_stale_names_test.exs:175 -- "on a kernel without socket destroy the stale name is reported and nothing is killed"

## 7. Recorded answers

- [ ] 7.1 Baseline the ex_sandbox isolation suite. At 85ac91c on macOS Docker it ran 738 of 783, with 45 failures, 23 of them "NOT DEMONSTRATED (host capability unavailable)" and others "bwrap: pivot_root: Operation not permitted". Run d7776fe the same way, or run 85ac91c on a Linux host. Done when this task lists each failure as environmental or as a defect with an ex_sandbox issue, and the count at each commit.
- [ ] 7.2 Explain why the leak rose from about one to about six descriptors a minute. The suspect is Axonn's CheckApplications forwarding to a tenant with nothing listening on 4000. Done when this task names the caller and the rate it produces, from the gateway journal or a reproduction, and says whether 1.1 closes it.
- [ ] 7.3 Decide whether ex_sandbox's `sandbox-gateway` branch merges into its `main`. Done when this task records the decision, the commit count at that time, and, if it merges, the ex_sandbox release that follows. An ex_sandbox 1.10 on hex, which would let the platform drop its git override, is a follow-up named here.
  Decision: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: merge `sandbox-gateway` into ex_sandbox's `main` once task 7.1's baseline shows no isolation failure the branch introduced, then cut the ex_sandbox release; whoever runs the merge records the commit count and the release here. Reason: the branch holds the descriptor fix the gateway runs on, and a branch-only fix is lost on the next release from `main`.

## 8. Release

- [ ] 8.1 Wait for the soak to end, no earlier than 2026-11-05 00:33 UTC, then deploy Axonn on the release that carries groups 1 to 6 and `deployment/FR-213`. Verify with `mix host.deploy`'s exit status and `mix host.probe`.
- [ ] 8.2 Restart the gateway on the new release with the gateway step of the Lagrange pin the product deployed: `mix host.gateway` when that pin carries `encapsulate-the-sandbox-libraries` task 4.1, and the product's `ops/host/deploy.sh --gateway` before that. Verify that the gateway unit's invocation id changed and that its probe sandbox started (`deployment/FR-091` S2), and record which step ran.
- [ ] 8.3 Read the gateway's open descriptor count each minute for an hour from `deployment/FR-213`'s reader (`deployment/FR-214` S5). Done when this task records the first and last readings and the forwards open at the end, and the last exceeds the first by no more than those forwards.
