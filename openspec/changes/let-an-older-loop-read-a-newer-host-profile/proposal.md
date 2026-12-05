## Why

One host profile, `~/.config/lagrange/loop_host.exs`, serves every product loop on a host, but each product runs the Lagrange its own pin names. When a newer Lagrange adds a profile key and the host's converge writes it, every loop pinned to an older Lagrange refuses to start (`coding-loop/FR-140`: "the loop SHALL refuse to start on a profile holding any other key"; the refusal is `closed/2` at `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:529`).

On 2026-12-05 at 05:08 the converge of loop host 217 wrote `steward: [every_minutes: 5]`, allowed since Lagrange 4e56137bc6 (2026-11-25). Reelsberry's pin fc034b1731 (2026-11-24) predates it, so its prepush and loop commands refused with "the host profile ... holds `steward`, which a host may not set" (`prepush-c9e00f18.log`, Reelsberry `day/inbox-wait.txt`) until the orchestrator removed the line by hand. Each later converge writes it back, and each future profile key will repeat this for whichever product pins behind it.

The refusal exists to keep behaviour (`repairs`, `batch_tasks`, ...) in the product's `loop:` settings. A key the loop does not know at all is not behaviour it could run differently; it is a setting from a newer loop.

The owner approved this draft in chat on 2026-12-05: "Approve it. Apply all fixes at once." (translated)

## What Changes

- **`coding-loop/FR-2038`: an unknown key is ignored, not refused.** A profile key the running loop knows neither as a profile key nor as a `loop:` setting is ignored with one warning per start naming the key and the file, and `status` lists it as ignored. A `loop:` setting key in the profile still refuses (`coding-loop/FR-140/S1`), and so does a known key with a bad value.

## Non-Goals

- Versioning the host profile file or splitting it per product.
- Changing which keys a profile may set.
- Raising the Reelsberry pin; that is its own step once green passes 4e56137bc6.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2038` (added; narrows the refusal of `coding-loop/FR-140`).

## Metric

- Loop starts and prepush runs refused because the host profile holds a key from a newer Lagrange. Baseline: every Reelsberry loop command on 217 from 05:08 to the manual edit on 2026-12-05. Target: 0. Falsified by such a refusal on a pin that contains this change.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex` (`closed/2`, the profile struct, the status block).
- `packages/lagrange_loop/test/lagrange/loop/host_profile_test.exs`.

## Consumers

- Every product loop pinned behind the host's newest Lagrange (Reelsberry and Axonn on 217).
