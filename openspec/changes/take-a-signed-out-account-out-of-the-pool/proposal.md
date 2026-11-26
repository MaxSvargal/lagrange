## Why

On 130.17.17.61 the loop's account pool names a second account,
`/home/dev1/.config/lagrange/claude/dev2`, that has never been signed in:
it holds no `.credentials.json` (read 2026-11-25). A turn that lands on it
gets `not signed in`, places a hold of `limit_wait` (30 min) and tries the
next account (`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:126`);
after the hold ends the account is tried again. From 2026-11-23 22:37 to
2026-11-25 08:19 UTC that made 50 holds of 30 to 109 min and 26
`notice` items for the orchestrator, all still open (MEASURED, design.md
`## Evidence`). No item reaches a person, the only one who can sign the
account in, and every run start records `sign_in ... "signed out"`.

The approved `hold-a-loop-through-a-sign-in-loss` (`coding-loop/FR-384`,
`coding-loop/FR-385`) covers an account that loses its sign-in during a
run, not one that was never signed in.

## What Changes

- **`coding-loop/FR-890`: an account signed out twice in a row leaves the
  pool until its credentials change, and a person is told once.** After a
  second `not signed in` on an account with no sign-in between, the turn
  pool skips it until its credentials file changes; one item for the
  person names the account and its login command, and closes when the
  credentials file appears or changes. The per-turn notices for that
  account stop.

## Non-Goals

- Signing in: only a person does that.
- Usage and rate limits (`coding-loop/FR-013`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-890`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`: the pool skips an
  account out for sign-in.
- `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex`: the sign-in
  hold lifts on a credentials change instead of a time.
- Tests: `packages/lagrange_loop/test/lagrange/loop/signed_out_account_test.exs`
  (new).

The app touched is `lagrange_loop`; the modules are `Accounts` and
`LimitHold`.

## Consumers

- The coding loop's turn pool on 130.17.17.61,
  `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`.
  - Cost: an account comes back only when its credentials file changes,
    not on a timer.
  - Escape hatch: removing the account from the pool settings, as today.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Sign-in holds on a never signed-in account per day | about 33 | 0 after the second |
| Items about it | 26 notices to the orchestrator | 1 item to the person |
