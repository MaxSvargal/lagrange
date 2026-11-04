## 1. The alert (ship now)

- [ ] 1.1 Add the `deploy.degraded` observation to `product-alert` `check_rows`, reading the last row of `deploys.log`; verify `deployment/FR-224/S1` to `S4` in `test_product_alert.py` with fixture logs; oracle: on `main` the S1 fixture fires nothing.

## 2. Adoption

- [ ] 2.1 Add `Lagrange.Hosting.Extension.adopt_gateway/1` over a fake gateway mechanism; verify `deployment/FR-225/S1` and `S2`; oracle: with the owed start removed, S1 reports `moved 0 of 3`.
- [ ] 2.2 Add `gateway_adopt` to `gateway.sh`; verify `deployment/FR-225/S3` with a stub release command and a failing probe; oracle: the stub records no call.
- [ ] 2.3 Hand Axonn the call in `ops/host/deploy.sh --gateway` as a change in its tree; verify by Axonn's deploy script test with fixture directories, not on a host.

## 3. On the shared host (operator)

- [ ] 3.1 At the next gateway switch, read the step's `moved M of N` line and `deploys.log`; verify the count matches `running_sandboxes` before the switch.
