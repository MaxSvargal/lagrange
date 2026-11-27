## Why

On 2026-11-27 Axonn's production run `01a21cad-5217-7c91-80fc-2da3d96a3deb` spent coder attempts 1 and 2 on a platform fault (`File.CopyError` on the drained gateway `axonn-gw1`) and was stopped at attempt 3. The person resumed it with "попробуй ещё раз собрать сайт". `Lagrange.Engine.Pause` relaunched the stopped stage with its attempt unchanged, so the verifier's first negative verdict landed on round 3 of 3 and the run ended `verification_exhausted`. The person asked the run to go on, and it stopped after one verdict.

## What Changes

- A person resuming a stopped step forgives every round counted before it, so the step starts a fresh bound, as deciding a `:bound_spent` gate already does (`engine/FR-561`).

## Impact

- `Lagrange.Engine.Pause` and `Lagrange.Engine.Pipeline.resumed_bound/2`.
