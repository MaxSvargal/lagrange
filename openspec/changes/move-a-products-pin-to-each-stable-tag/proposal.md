## Why

A product sees a Lagrange fix only when a person moves its Lagrange pin.
On 2026-11-20 Axonn's loop on the loop host (217.194.148.240) ran on an old
pin without `coding-loop/FR-586` and `coding-loop/FR-587`, which were
already on Lagrange `main`, and stalled on the faults they fix. RESHER and
Axonn both waited for a person to run `mix lagrange.upgrade` and push the
bump; the decision log of 2026-11-20 records one such RESHER bump made by
hand ("check-host routing needs new lagrange in resher").

The owner's dependency rule (standing permission 15, 2026-11-19) keeps hex
dependencies updated automatically through the normal gates
(`refresh-each-lock-within-its-requirements-weekly`), but a git pin of
Lagrange is not a hex dependency and nothing moves it. The watch only
follows a pin that a landed commit already moved (`Lagrange.Loop.Pin.advance/4`,
`packages/lagrange_loop/lib/lagrange/loop/pin.ex:58`), and `mix lagrange.upgrade`
(`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:88`) runs only when a
person starts it.

Where a product's pin may point is already decided:
`pin-products-to-a-stable-release-tag` (owner, 2026-11-08) has products pin
`stable-YYYY-MM-DD` tags cut only on a green prepush and a green canary,
never `main`; the owner's word of the same day has stable tags taken from
`green` only. That change leaves "moving a product for it" to the product's
orchestrator, a hand step per product per tag. This change takes that step:
the product's own watch moves the pin to each new stable tag through the
product's own gates.

## What Changes

- **The watch moves the pin to the newest stable tag
  (`coding-loop/FR-653`).** At each tick, when the base's `mix.lock` pins
  Lagrange by git and the pin's URL holds a `stable-*` tag (the newest by
  name) whose commit descends from the locked commit, the watch, once per
  tag, cuts `lagrange-pin/<tag>` from the base head in a worktree, runs
  `mix lagrange.upgrade TAG --json` there (which runs the upgraders and the
  product's `mix precommit`), commits the result with the message the task
  wrote, and lands the branch through the land queue graded by the
  product's `finish_gate`, pushed as the loop's own landings are.
- **A red step leaves the pin.** A failed upgrade step or a red finish gate
  leaves the base and its pin unchanged and opens one item for the
  orchestrator, keyed `pin-bump:<tag>`, naming the failing step and the last
  lines of its output. The same tag is not tried again; the next tag is.
- **The loop host cuts the tag (`deployment/FR-487`).** A new
  `lagrange-stable-tag MIRROR SHA`, run by `lagrange-green` after it moves
  green and by `lagrange-canary` after an `ok` row, tags SHA
  `stable-YYYY-MM-DD` in the mirror when green is SHA and the repository's
  last canary row for SHA is `ok`: at most one tag a day and one per
  commit. The owner answered the open question (b) on 2026-11-20.
- A repository whose lock pins no Lagrange (Lagrange itself), whose pin URL
  holds no stable tag, or whose newest tag does not descend from the locked
  commit, does nothing; a base paused by an `all` hold waits.

## Non-Goals

- `mix lagrange.release.tag` of `pin-products-to-a-stable-release-tag`
  task 1.1 stays the by-hand cut; the host cut here needs no person.
- Pinning a product to `main` or `green`: the written decision is tags.
- Moving a pin backwards, to a tag older than the locked commit.
- Repairing a product the new tag breaks: the item names the step, and
  `take-product-proposals-through-intake-branches` carries a `blocking`
  report.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-watch`: `coding-loop/FR-653` (added).
- `deployment`: `deployment/FR-487` (added).

## Impact

- `lagrange_loop`: a new `Lagrange.Loop.PinBump`, called by
  `Lagrange.Loop.Watch.tick/2` after the staging pass.
- `lagrange_host`: role `loop_host` installs `lagrange-stable-tag`, and
  `lagrange-green` and `lagrange-canary` run it.
- `pin-products-to-a-stable-release-tag`: its Non-Goal "Moving a product
  for it" is now done by the product's watch; its task 2.2 (`mix
  lagrange.upgrade TAG` as one revertible commit) is the step this change
  runs.

## Consumers

- RESHER's watch on the dev server, `packages/lagrange_loop/lib/lagrange/loop/watch.ex`:
  one landed pin commit per stable tag with no person's step.
  Cost: the tick that takes a tag runs the upgrade, the product's precommit
  and its finish gate in line, as the staging pass does, about one prepush
  per tag.
  Escape hatch: an `all` hold pauses it with the rest of the loop; a person
  may still run `mix lagrange.upgrade` by hand, after which the watch finds
  nothing to move.
- Axonn's and Reelsberry's watches on the loop host, `packages/lagrange_loop/lib/lagrange/loop/pin_bump.ex`:
  the same, so a
  product loop no longer runs on a pin older than the newest stable tag.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.
