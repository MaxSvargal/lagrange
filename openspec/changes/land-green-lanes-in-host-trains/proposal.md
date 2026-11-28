## Why

Landing is still an orchestrator's act. On 2026-11-19 the orchestrator
built trains by hand: it chose the green lanes, ran
`mix lagrange.land BRANCH... --batch NAME --push` from the Mac, waited on
the host prepush and pushed `main` (standing permission 4 of the owner).
Each of those steps has fixed rules and needs no model.

Most of the train is already approved and partly built:

- One land queue per repository and one lander (`coding-loop/FR-155`,
  `Gatehouse.OpenSpec.Land`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:120`);
  batches proven on the merge tree under a host seat with bisection
  (`coding-loop/FR-454` to `FR-459`, approved, not built); a converged
  loop enqueues and ends (`coding-loop/FR-556`, approved, not built); the
  landing command moved into `lagrange_loop` on the queue
  (`coding-loop/FR-535`).
- The steward's `land` verb runs `mix lagrange.land ... --batch ... --push`
  for a green `prepush` row that names branches
  (`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:108-117`,
  `packages/lagrange_loop/lib/lagrange/loop/steward.ex:199-209`).
- The mirror forwards every pushed head to GitHub (`deployment/FR-303`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:39`).

Four gaps are left, read on the base at `b335cd8f8`:

1. **Nothing starts the lander.** `Gatehouse.OpenSpec.Land.run/2` runs only
   when a person calls `mix gatehouse.land run`, or inside a loop that lands
   its own entry as owner (`packages/lagrange_loop/lib/lagrange/loop/land.ex:80-86`,
   `packages/lagrange_loop/lib/lagrange/loop/runner.ex:806`). `Lagrange.Loop.Watch.tick/2` never calls it
   (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:72-100`). Once `coding-loop/FR-556` makes a loop enqueue and
   end, its entry waits for a person.
2. **A lane cut on the Mac cannot join the host's train.** The queue lives
   under the checkout's common git directory (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43-59`), so the host
   sees only its own loops' branches. A lane reaches the host only by a
   push to the mirror, which nothing reads as a request to land.
3. **`green` moves with `main` whatever the finish gate was.** The runner
   lands with `push: true` whenever the repository pushes and the base is
   `main` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:803-808`), and the push sends the merge to both `main`
   and `green` (`packages/lagrange_loop/lib/lagrange/loop/land.ex:175-182`). A loop whose `finish_gate` is
   `precommit` (allowed by `Lagrange.Loop.Config`, default `prepush`,
   `packages/lagrange_loop/lib/lagrange/loop/config.ex:51`) thus moves `green` on a tree no prepush proved.
4. **The forward sends `main` to GitHub before any proof.** The hook pushes
   `+refs/heads/*` as soon as the mirror receives a push
   (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:36-41`), and `lagrange-green` moves `green` with
   `update-ref` in the mirror, which runs no hook
   (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:86`).
   The owner's rule, that Lagrange `main` reaches origin only after a green
   prepush on that exact tree, is kept today only by the orchestrator.

## What Changes

- **The watch starts the lander (`coding-loop/FR-598`).** At each tick,
  when the land queue holds an entry no live owner holds and no live
  lander holds the lock, the watch starts `mix gatehouse.land run` in its
  own unit and does not wait. `land: [auto: false]` turns it off.
- **A branch pushed to the mirror under `train/` joins the host's train
  (`coding-loop/FR-599`).** The watch fetches each `train/NAME` head it has
  not queued, adds a worktree for it and enqueues it with the change its
  commits' `Change:` trailer names. After the entry lands or is returned,
  the watch deletes `train/NAME` on the mirror and the returned findings
  go to the inbox item of the change.
- **`green` moves only with a prepush of the exact tree
  (`coding-loop/FR-600`).** A landing moves `main` and `green` in one push
  only when its finish gate was `prepush` and the merge's tree is the
  graded tree; otherwise it pushes `main` alone, and `green` waits for a
  proof of that tree (`deployment/FR-258`, `FR-359`).
- **The forward sends `main` only at `green` (`deployment/FR-443`).** The
  mirror's forward of `deployment/FR-303` pushes `refs/heads/main` to the
  forward URL only when `main` and `green` name the same commit, and
  forwards the other refs as before. `lagrange-green`, after it moves
  `green`, forwards `main` and `green` the same way.

## Non-Goals

- The queue, the lander's steps, batching and bisection: approved in
  `land-every-lane-through-one-queue` and
  `prove-landings-in-measured-batches`. This change only starts the
  lander and feeds it.
- A loop's own enqueue and repair run: `keep-coding-while-the-train-proves`.
- Moving `mix lagrange.land` into the package: `coding-loop/FR-535`.
- Pushing RESHER or Axonn anywhere; a product row without `forward:` gets
  no forward, as today.
- Any credential for the forward; the deploy key stays a person's act
  (`deployment/FR-303`).
- A merge of lanes that conflict: the lander returns them as today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-598`, `coding-loop/FR-599` and
  `coding-loop/FR-600` (added).
- `loop-host`: `deployment/FR-443` (added).

## Metric

- Trains the orchestrator built by hand on 2026-11-19: at least one
  (observed, not timed). Target 0 a day once the lander starts itself.
- Minutes from a lane's `train/` push to its landing on the mirror's
  `main`: no baseline; task 4.1 reads it from the land log as
  `MEASURED <date>`.
- `main` commits on the forward URL with no passed prepush of their tree:
  task 4.1 counts them for the week before; target 0.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch` (the lander start and the
  `train/` intake), `Lagrange.Loop.Land` (`publish/5`, the tree check),
  `Lagrange.Loop.Runner` (`land/3`), `Lagrange.Loop.Config` (`land:`).
- `gatehouse_openspec`: `Gatehouse.OpenSpec.Land.status/1` is read; not
  changed.
- `lagrange_host`: the `loop_host` role's `templates/post-receive.j2` and
  `files/lagrange-green`.
