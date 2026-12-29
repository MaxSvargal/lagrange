## 1. Push

- [x] 1.1 (`coding-loop/FR-1545`) `HostProfile` takes `push:`; the `loop_host` role writes it from the account row, `true` by default when `origin` is the host's mirror. Test: a profile with `push: true` and a landing that records `pushed=true`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex:863 -- the host profile's push never reaches the settings
  Caught-by: packages/lagrange_loop/test/lagrange/loop/host_profile_push_test.exs:48 -- the landing records pushed=false
- [x] 1.2 (`coding-loop/FR-1546`) A landing prepush accepts a base ahead of the mirror only by this host's unpushed `landed` merges, and the next push carries them. Test: one unpushed landing, then another loop's landing.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/unpushed.ex:26 -- any commit ahead of the mirror is accepted
  Caught-by: packages/lagrange_loop/test/lagrange/loop/landing_ahead_test.exs:101 -- a landing over a hand commit converges
- [ ] 1.3 (`coding-loop/FR-1545`) {needs: orchestrator} Once the pin of every product on the host reads `push:`, set `push: true` on the loop's account row and converge it. Until then the role leaves the key out, because an older loop refuses a profile with a key it does not know. Verify: the next landing's event on the host records `pushed: true`.
