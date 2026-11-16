## Why

Every push of Lagrange `main` is proved on the loop host by a whole `mix
prepush` (`deployment/FR-258`, `deployment/FR-262`). Its test step already
runs only the tests whose closure has no recorded pass, and the seats share
those passes (`deployment/FR-263`). The static steps do not work that way:
format, credo, boundary, sobelow per package, the OpenSpec check and the
rest read the whole tree on every push, whatever the push changed. On the
recorded local runs of 2026-11-09 they cost between 194 s and 968 s each
beside the tests, and a push that changes nine files pays them in full.
`design.md` holds the measurements.

## What Changes

- `mix gatehouse.run GATE --since REF` (and `mix prepush --since REF`)
  scopes a whole gate's steps by the paths changed since REF, as
  `precommit` scopes them by its diff. It runs every step whole when REF
  is no ancestor of HEAD, the diff cannot be read, or `.gatehouse.exs` or a
  test global changed, and a scoped run records no commit pass
  (`verification/FR-1180`).
- `lagrange-prepush` takes an optional SINCE and passes it on.
  `lagrange-green` proves each landed tip since `green` when `green` is its
  ancestor, and whole when there is no `green` or the last whole proof
  failed. Each whole verdict goes to `lagrange-green-full` in the mirror
  (`deployment/FR-295`).
- A nightly `systemd --user` timer per prepush account asks
  `lagrange-green` for a whole `mix prepush` of the tip, even when `green`
  already covers it. A red nightly proof marks main red the way a red
  per-push proof does today, and the proofs after it stay whole until one
  passes.
- No gate step is added, removed or loosened: the change alters only when
  the existing steps run and over which paths.

## Non-Goals

- The test step. It keeps its recorded-pass selection; a keyless run of
  every test is `block-the-next-landing-on-a-red-full-run`'s
  `gates/FR-010`.
- Rewinding `green` after a red nightly proof. `green` stays where the last
  passing proof put it, as for any red proof today; the marker tells the
  loops and the person.
- Local `mix prepush` before a push. A person or lane runs it whole as
  today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1180`.
- `deployment`: adds `deployment/FR-295`.

## Impact

- `gatehouse`: `Gatehouse.Gates` (the `since:` option), the `--since` switch of
  `mix gatehouse.run`, and `changed:` passed through `run_with_ledger/3`.
- `lagrange_host`: the `loop_host` role's `lagrange-prepush`,
  `lagrange-green`, the green path and service units, and the new
  `lagrange-green-full.timer` and `.service`.
- `ops`: the `Ops.DiffScope` moduledoc names the scoped prepush.

## Consumers

- Axonn, Reelsberry, RESHER: `mix gatehouse.run prepush --since REF` is new
  and opt-in; their gates run as before without it. Their loop hosts, if
  they mark a repository `prepush: true`, get the since proof and the
  nightly timer with the role.
  Cost: none in code; one whole prepush per night on the loop host.
  Escape hatch: set `lagrange_loop_green_full_schedule` to another
  calendar; a proof whose diff touches a global runs whole by itself.
