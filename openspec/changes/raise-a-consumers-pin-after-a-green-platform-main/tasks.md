## 1. The raise lane (`platform/FR-317`)

- [x] 1.1 Create `packages/lagrange_loop/test/lagrange/loop/pin_raise_test.exs` with a `# protects:` header for `platform/FR-317` and fixtures of design D2: a bare dependency repository with commits A, G and M, a consumer with a bare mirror whose root `mix.exs` pins the dependency by `git:` and `ref:` (`manager: :make, app: false, compile: false`, so `deps.get` compiles nothing), and a stub precommit read from the environment. Write S1, S2, S4 and S5 first, red on the base, where no `raise` command exists. Then add `Lagrange.Loop.PinRaise` with the lane, the four steps and the refusals for a non-Lagrange dependency, the `pin-raise:DEP` inbox item of design D5, the intake push of D3, and the `raise` command of `mix lagrange.loop`; generalise `Lagrange.Loop.Pin.of/1` to any git dependency by D2. Verify S1, S2, S4 and S5, and `watch_pin_test.exs` of `coding-loop/FR-319` unchanged. Oracle: a raise that edits `mix.lock` alone leaves S1's `mix.exs` at A and fails S1; one that removes the item on any run fails S2's second run. {tokens: 70000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin_raise.ex -- `raise` ran `mix deps.update dep` without moving the `ref:` in `mix.exs`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pin_raise_test.exs:122 -- "a green raise is handed to the train" (the lane held nothing to commit; `hand` failed)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin_raise.ex -- every run closed the `pin-raise:dep` item before it started
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pin_raise_test.exs:167 -- "a red precommit keeps the old pin and names the step" (the second run opened a new item)
- [x] 1.2 After 1.1, write S3 first in the same file, red while a consumer without an intake gets nothing. Then enqueue the lane branch in the checkout's land queue through `Gatehouse.OpenSpec.Land` by design D3. Verify S3 and S1. Oracle: pushing to the mirror whenever no prefix is set leaves S3's queue empty and pushes a branch S3 says is absent. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin_raise.ex -- `hand` pushed to the mirror with an empty prefix when no intake is set
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pin_raise_test.exs:205 -- "a consumer without an intake enqueues the lane" (the land queue was empty)
- [x] 1.3 After 1.1, write S6 first in the same file with the fixture framework of `platform/FR-271/S5`, red while `raise lagrange` takes the generic path. Then route `lagrange` through `mix lagrange.upgrade SHA --json` and report its steps under their names by design D2. Verify S6 and `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_root_pin_test.exs`. Oracle: the generic path's `mix deps.update lagrange` leaves `lagrange_source/1`'s `ref:` at A, which S6 reads. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin_raise.ex -- `lagrange` took the generic path (`raise`, `deps.get`, `precommit`), never calling the upgrade
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pin_raise_test.exs:344 -- "a Lagrange pin is raised through the upgrade" (no upgrade ran; the generic `raise` rewrites `lagrange_source/1`'s `ref:` too, so the step names and the upgrade call are what S6 reads)

## 2. The watch (`coding-loop/FR-625`, `coding-loop/FR-626`)

- [ ] 2.1 After 1.1, create `packages/lagrange_loop/test/lagrange/loop/watch_pin_raise_test.exs` with a `# protects:` header for `coding-loop/FR-625` and `coding-loop/FR-626`, an estate fixture read by `Gatehouse.Estate` of `declare-the-estate-and-check-every-connection` and a stub unit starter. Write `coding-loop/FR-625/S1` to `S4` first, red on the base, where the tick starts no raise. Then add the pin step to `Lagrange.Loop.Watch.tick/2` after `Pin.settings/3`: the `ls-remote` target of design D4, the start rules and one raise per dependency. Verify S1 to S4 and `watch_test.exs`. Oracle: a rule that skips a target only while a raise runs restarts S2's red target on every tick; one that raises every target in order starts G2 in S3. {tokens: 60000}
- [ ] 2.2 After 2.1, write `coding-loop/FR-626/S1` and `S2` first in the same file, red while `status` prints no pin. Then add the pin lines and the `pins` field of `mix lagrange.loop status` from the watch's last read, with its time, by design D6. Verify S1, S2 and `status_test.exs`. Oracle: counting commits from the pin to the dependency's `main` in place of its target prints 5 for S1's fixture, whose `main` is two commits past `green`. {tokens: 30000}

## 3. Documentation

- [x] 3.1 {no-behavior: documentation} Add one paragraph to the `mix lagrange.loop` task documentation naming the raise modes, the `pin-raise:DEP` item and how to retry a red target (`mix lagrange.loop raise DEP --to SHA`). Verify `mix help lagrange.loop` prints the paragraph. {tokens: 10000}

## 4. Consumers

- [ ] 4.1 {orchestrator: pin the host repository's Lagrange dependency by `lagrange_source(git: URL, ref: SHA)` with a lock line at the dev server's `green`, in the host repository, and mark it in the estate} After 2.1 lands, give the host repository the pin form of `platform/FR-271`, so its converge runs a locked Lagrange and its pin is reported and raised like any consumer's. Verify `mix lagrange.loop status` in a checkout of the host repository, or the estate check, names its pin and lag. {tokens: 15000}
- [ ] 4.2 {orchestrator: decide Open Question 1 of design.md and, if (a), write the SCR to task 2.1 of `pin-products-to-a-stable-release-tag`} Before any consumer's pin is set to `after_green_main`, settle how a `green` commit and a `stable-*` tag relate. Verify the SCR is accepted or the question is answered in design.md. {tokens: 10000}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `MIX_ENV=test mix gatehouse.openspec.check` and `openspec validate raise-a-consumers-pin-after-a-green-platform-main --strict`. Verify each exits 0. {tokens: 15000}
