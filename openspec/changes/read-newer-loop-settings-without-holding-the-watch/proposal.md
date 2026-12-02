## Why

When the base's `.gatehouse.exs` gains a top-level key that the watch's
pinned code does not know yet, the watch holds every change of the
repository until someone raises the pin. The key was already validated by
the newer code on the commit that added it, so the hold stops the loop for
a key the running watch would not even read
(`packages/lagrange_loop/lib/lagrange/loop/pin.ex:162`; counts in
`## Evidence`).

## Evidence

Read by lane loopanalysis-1202 on 2026-12-02 from the Lagrange watch
journal on the loop host (`lagrange-loop-lagrange`). Not a timed
measurement:

- From 2026-11-30 18:29Z to 2026-12-01 12:33Z, about 18 hours, every
  Lagrange watch tick logged "waiting 1, .gatehouse.exs: the loop settings
  on main are not readable by the running code: unknown keys
  [:dsl_rules, :dsl_examples, :doctests, :rule_checks]" (1056 journal
  lines) and started nothing; the Lagrange loop started 0 task runs on
  2026-12-01. With the pool of 12 slots that is about 216 slot-hours.
- It happened before: `rehearse-the-loop-through-injected-faults`
  (design.md:27) records the same stop on "unknown keys [:read_only]".
- Mechanism: the watch reads the settings through `Pin.settings/3`
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:94`), whose
  `Gatehouse.Config.validate/1` calls `Keyword.validate!/2`
  (`packages/gatehouse/lib/gatehouse/config.ex:344`); the
  `ArgumentError` is rescued at
  `packages/lagrange_loop/lib/lagrange/loop/pin.ex:162` into
  `{:held, {".gatehouse.exs", reason}}`, which starts nothing. A pin move
  restarts the watch (`packages/lagrange_loop/lib/lagrange/loop/pin.ex:137`),
  but nothing moves the pin for a settings key.

## What Changes

- **`coding-loop/FR-1990`: the watch runs on settings it can read and
  names the keys it cannot.** The watch reads the base's settings with
  top-level keys unknown to its running code left out. It keeps running
  on the known keys, and the `pin:<base>` item names the left-out keys,
  the running Lagrange version and the pin raise that would read them; the
  item closes when the keys are known. A known key with a value the
  running code refuses still holds the watch, as today. The commit gate
  keeps validating every key strictly.

## Non-Goals

- Raising the pin itself: approved `raise-a-lagging-product-pin-from-the-steward`.
- Restarting a running watch onto new code after a converge:
  `restart-a-loop-unit-onto-new-code`.
- Unknown keys inside a known section: a section's own validation decides
  them as today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1990` (added).

## Metric

- Watch hours held by settings keys the running code does not know:
  about 18 h on 2026-11-30 to 2026-12-01 (Lagrange). Target 0.
- Probe: a read of the last 24 h of the watch journals finds no line
  "not readable by the running code: unknown keys" (exit 0, read-only).
- Owner: orchestrator.

## Impact

- `packages/lagrange_loop`, app `lagrange_loop`: `Lagrange.Loop.Pin`
  (`settings/3` splits unknown keys from refused values) and
  `Lagrange.Loop.Watch` (reads with the lenient mode).
- `packages/gatehouse`: `Gatehouse.Config` gains a read that returns the
  unknown top-level keys instead of raising; `mix precommit` keeps the
  strict read.
