## 1. The slot node's flags

- [x] 1.1 Render the distribution port into `slot.vm.args.j2` and name the file as `RELEASE_VM_ARGS` in the slot environment (`deployment/FR-086` S3). Verify with `packages/lagrange_host/test/slot_rpc_test.exs`; oracle: a real release started on the rendered files registers the pinned port, and `rpc` with the same environment answers.
      Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/templates/slot.env.j2 -- the `ERL_FLAGS` line restored and `slot.vm.args.j2` removed
      Caught-by: packages/lagrange_host/test/slot_rpc_test.exs -- "rpc runs beside the slot node and skips the wait its peer costs the node"
- [x] 1.2 Move `sync_nodes_optional` and `sync_nodes_timeout` from `ERL_ZFLAGS` to `slot.vm.args.j2` (`deployment/FR-086` S1, S2, S3). Verify with `packages/lagrange_host/test/slot_rpc_test.exs` and `packages/lagrange_engine/test/lagrange/engine/slot_nodes_test.exs`; oracle: with the peer slot down, `start` takes at least the 2 s peer wait and `rpc` answers in under 1.5 s; two peers booted on the rendered line connect.
      Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/templates/slot.env.j2 -- the `ERL_ZFLAGS` line restored and the `sync_nodes` line removed from `slot.vm.args.j2`
      Caught-by: packages/lagrange_host/test/slot_rpc_test.exs -- "rpc runs beside the slot node and skips the wait its peer costs the node" (rpc took 2320 ms)
- [x] 1.3 Install each slot's flags file in the platform role and keep the cohost stand-in node on it. Verify that `units.yml` reads and writes `/etc/<product>/slot-<slot>.vm.args` beside the slot environment.
      Fault-injection: none recorded; no test converges `units.yml`

## 2. On a VM and on the host

- [ ] 2.1 Run the cohost Molecule scenario. Done when the stand-in nodes still hold their distribution ports.
- [ ] 2.2 On a host, converge and redeploy, then run `bin/<product> rpc` as the product account with the slot's environment. Done when it answers without `eaddrinuse` and in well under 2 s.
