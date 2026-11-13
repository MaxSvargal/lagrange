## 1. Hold the turn

- [ ] 1.1 Write `coding-loop/FR-384/S1` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/sign_in_hold_test.exs` (scripted agent, test clock and `:sleep` seam of `Accounts`); red while `signed_out/2` returns an error. Then make `attempt/4` wait and retry by design D1, add `sign_in_wait` to `Config`, and change the message by D3. Verify S1, S3 and `accounts_test.exs`. Fault-injection plan: make the wait return after one loop without re-running the turn; S1 fails because it expects the third turn's result. Oracle: a wait that never ends passes S1 and is caught by S2's clock bound.
- [ ] 1.2 Write `coding-loop/FR-384/S2` first in the same file, through the runner with the scripted agent; red while the runner records `harness_fault` and `:failed`. Then park by design D2: ask naming each login, a `question` inbox item, outcome not `failed`. Verify S2 and the runner's existing fault tests. Fault-injection plan: keep `{%{st | session: nil}, :failed}` for this error; S2's outcome assertion fails. Oracle: parking for every harness fault passes S2 and fails the existing missing-executable test, which must still end `failed`.
- [ ] 1.3 Make the notices say when the next check is and the ceiling (`limit_notify/2` clause `none_signed_in`); verify the `limit_hold` event payload and the inbox reason in S1's test. Fault-injection plan: drop `until` from the payload; the assertion on the payload fails. Oracle: a payload that carries a stale `until` from an earlier hold fails the second wait's assertion.

## 2. Restart in the watch

- [ ] 2.1 Write `coding-loop/FR-385/S1`, `S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_harness_fault_test.exs`; red while `decide/2` lists every `failed` loop as ended. Then implement design D4 in `ended/3` and `decide/2` and add `harness_restarts` to `Config`. Verify the three scenarios and `watch_test.exs`, `watch_orphan_test.exs`. Fault-injection plan: restart on any `failed` loop; S2 fails. Oracle: ignoring the hold passes S2 and S3 and fails S1's before-T decision.

## 3. The cause

- [ ] 3.1 On the loop host, collect the evidence of design Q1: raw `authentication_failed` events of the 09:55Z turns, `.credentials.json` mtimes and `expiresAt` per account against 09:44Z, and one controlled `claude auth status --json` run beside a turn in flight on a rehearsal account. Record the findings in the design and answer Q1. Verify the design names one cause or says none was found. {person: person/001-find-what-signed-the-cli-out.md} {no-behavior: a recorded investigation; no logic}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate hold-a-loop-through-a-sign-in-loss --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
