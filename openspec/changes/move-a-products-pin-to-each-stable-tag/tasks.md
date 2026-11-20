## 1. The pin bump

- [x] 1.1 Write `coding-loop/FR-653/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/pin_bump_test.exs`, with a fixture Lagrange repository holding the tag, the product's `deps/lagrange` cloned from it, and the upgrade and grade seams stubbed; S1 to S3 red on the base, where no module moves the pin. Then add `Lagrange.Loop.PinBump.tick/4` and call it from `Lagrange.Loop.Watch.tick/2` after the staging pass, its result under `:pin_bump`. Oracle: a bump keyed by the base commit instead of the tag tries again on the second tick of S2; a bump that compares tag names alone moves the pin backwards in S4's last case; a bump that lands without the grade lands S3. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/pin_bump_test.exs test/lagrange/loop/watch_pin_test.exs` green, S1 to S3 red on the base.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin_bump.ex -- `newer/5` takes any tag other than the locked commit, skipping the ancestry check (S4 red)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pin_bump_test.exs:162 -- "nothing to move runs nothing"

## 2. Gates

- [ ] 2.1 Run `mix compile --warnings-as-errors` in `packages/lagrange_loop`, `mix openspec.check` and `openspec validate move-a-products-pin-to-each-stable-tag --strict`. Verify each exits 0. {tokens: 5000} {no-behavior: gate runs; no logic}

## Open questions

- Cutting the tags. Products see a fix only at the next `stable-*` tag, and `pin-products-to-a-stable-release-tag` has the Lagrange orchestrator cut each tag by hand after the proof. Options: (a) keep the hand cut; (b) cut a tag automatically when a commit's `green` move and its host canary row are both green, at most one a day. Recommended: (b), as an amendment to `pin-products-to-a-stable-release-tag` task 1.1, since without it the pin bump of this change waits on a person per tag and the observed Axonn stall repeats.
