## Why

Every loop landing on the 217 loop host (2026-11-28 and 2026-11-29) stayed on the host's local
`main` with `pushed=false` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:889`): the host
profile carries no `push:`, so `push/2` never runs. Each later landing prepush of every other loop
then refused "the base is not the mirror's" until the orchestrator fetched the landing to the Mac,
ran a prepush there and pushed it. Five landings in twelve hours (carry-a-finished-change-to-its-archive,
cap-the-unauthorized-calls, start-a-loop-run-from-its-fetched-base, keep-the-loop-host-moving,
pass-the-host-tiers-on-the-loop-host) each waited 30 to 90 minutes on that hand step.

## What Changes

- (`coding-loop/FR-1545`) The host profile takes `push: true | false`, and the `loop_host` role
  writes it from the host row (`push` on the account, default `true` where `origin` is the host's
  own mirror, `coding-loop/FR-685`). A loop on such a host pushes each landing to the mirror at
  once, through its hooks.
- (`coding-loop/FR-1546`) When a push fails, a loop's landing prepush accepts a local base ahead
  of the mirror only by landings this host's loops recorded as `landed` with `pushed=false`, and
  the next landing pushes them all; any other commit ahead still refuses.

## Impact

`packages/lagrange_loop/lib/lagrange/loop/host_profile.ex`, `runner.ex` (`push/2`),
`packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2`, the prepush
base check, with tests.

Operator 2026-11-29: «Применяй все предложения, я согласен» (the orchestrator's report proposed it).
