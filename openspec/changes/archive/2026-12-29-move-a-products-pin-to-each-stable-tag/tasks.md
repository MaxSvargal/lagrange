## 1. The pin bump

- [x] 1.1 Write `coding-loop/FR-653/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/pin_bump_test.exs`, with a fixture Lagrange repository holding the tag, the product's `deps/lagrange` cloned from it, and the upgrade and grade seams stubbed; S1 to S3 red on the base, where no module moves the pin. Then add `Lagrange.Loop.PinBump.tick/4` and call it from `Lagrange.Loop.Watch.tick/2` after the staging pass, its result under `:pin_bump`. Oracle: a bump keyed by the base commit instead of the tag tries again on the second tick of S2; a bump that compares tag names alone moves the pin backwards in S4's last case; a bump that lands without the grade lands S3. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/pin_bump_test.exs test/lagrange/loop/watch_pin_test.exs` green, S1 to S3 red on the base.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin_bump.ex -- `newer/5` takes any tag other than the locked commit, skipping the ancestry check (S4 red)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pin_bump_test.exs:162 -- "nothing to move runs nothing"

## 2. The stable tag

- [x] 2.1 Write `deployment/FR-487/S1` to `S4` first in `packages/lagrange_host/test/loop_host_stable_tag_test.exs`, over a bare mirror, a verdict stream written by `lagrange-verdict`, and for S4 `lagrange-canary` with the heavy door stubbed; S1 and S4 red on the base, where no helper exists. Then add `files/lagrange-stable-tag`, run it from `lagrange-green` after the green move and from `lagrange-canary` after an `ok` row, and install it in `tasks/checkouts.yml` at `lagrange_loop_stable_tag`. Oracle: a helper that reads the last canary row of any repository tags S2's warned case, where another repository's ok row follows; one that ignores green tags S2's first case. {tokens: 40000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_stable_tag_test.exs test/loop_host_canary_test.exs` green, S1 and S4 red on the base.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-stable-tag -- the stream filter drops `"repo":"<name>"`, so another repository's ok row counts (S2 red)
  Caught-by: packages/lagrange_host/test/loop_host_stable_tag_test.exs:81 -- "no agreement cuts nothing"

## 3. Gates

- [x] 3.1 Run `mix compile --warnings-as-errors` in `packages/lagrange_loop` and `packages/lagrange_host`, `mix openspec.check` and `openspec validate move-a-products-pin-to-each-stable-tag --strict`. Verify each exits 0. {tokens: 5000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.

## Open questions

- Cutting the tags. Answered by the owner through the orchestrator on 2026-11-20: (b), cut a tag automatically when a commit's `green` move and its host canary row are both green, at most one a day; done as task 2.1 here (`deployment/FR-487`) rather than amending the approved `pin-products-to-a-stable-release-tag`.
