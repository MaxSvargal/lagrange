## 1. The host's install set

- [ ] 1.1 Write `deployment/FR-602/S1` and `S2` in `packages/lagrange_host/test/host_loop_product_pins_test.exs`: a host repository and a product checkout whose `mise.toml` adds `"aqua:jqlang/jq" = "1.8.1"` resolve `lagrange_toolchain_pins` holding it; a tool pinned twice refuses. Verify both fail before the code. Fault-injection plan: read only the declaring file; S1 goes red. Resolve a later file over an earlier one silently; S2 goes red. {tier: standard}
- [ ] 1.2 Extend `LagrangeHost.LoopPins.read/1` and the expression of `packages/lagrange_host/lib/lagrange_host/playbook.ex` over the declaring root and each checkout row's root (design D1). Verify 1.1 and `packages/lagrange_host/test/host_loop_pins_test.exs` pass.
- [ ] 1.3 Write `deployment/FR-603/S1` in the same file: render the install set for the host and the product checkout and assert every product pin is in it. Verify it fails with the pin removed from the set. Fault-injection plan: drop the checkout rows from the read; S1 goes red naming the pin.

## 2. The gate stop

- [ ] 2.1 Write `testing/FR-1555/S1` and `S2` in `packages/gatehouse/test/gatehouse/preflight_mise_stop_test.exs`: a checkout pinning a tool the host lacks ends `environment` kind `toolchain`, exit 75, no verdict, naming the pin and the toolchain converge; a pin that is installed passes. Verify both fail before the code. Fault-injection plan: keep the fix `mise install`; S1 goes red. Classify every `mise` failure as environment; S2 goes red. {tier: standard}
- [ ] 2.2 Change `packages/gatehouse/lib/gatehouse/preflight/mise.ex` and the gate runner's kind mapping (design D2). Verify 2.1 and `packages/gatehouse/test/gatehouse/gate_preflight_test.exs` pass.

## 3. Gates

- [ ] 3.1 `mix precommit`, the `lagrange_host` and `gatehouse` suites and `mix openspec.check` are green. {no-behavior: gate runs} {tier: standard}
- [ ] 3.2 Converge dev-server-host and check-host-178 with `--tags toolchain` once and read back the product's pins. {no-behavior: host converge, person step} {tier: standard}
