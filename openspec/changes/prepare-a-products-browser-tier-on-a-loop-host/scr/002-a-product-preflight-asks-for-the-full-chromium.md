# SCR-002: a product's preflight at an older gatehouse pin asks for the full chromium, which the role does not install

Status: accepted

Recommended: install the full `chromium` beside `chromium-headless-shell` with one `npx playwright install chromium chromium-headless-shell`, and run it again whenever a pinned browser directory has no `INSTALLATION_COMPLETE` marker, not only when the Playwright version stamp moved.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-358`
Iterations affected: task 2.3
Cost to date on this criterion: $0.00

## Current text

> ... and SHALL run `npx playwright install chromium-headless-shell` from it,
> so the browser is the one the installed Playwright pins, when that version or
> the account's browser cache changed.

and, in the proposal's non-goals, "Browsers other than `chromium-headless-shell`".

## Why the loop cannot satisfy it

MEASURED 2026-11-16 on `dev1@130.17.17.61`: the nightly full proof of RESHER
(`2f938b21`) and every RESHER prepush after it exited 75 with "Playwright
browser chromium-1248 is not in /home/dev1/.cache/ms-playwright". The cache
held `chromium_headless_shell-1248` and `ffmpeg-1013`, exactly what this
requirement installs.

RESHER pins Lagrange `a2a819ae7`, whose `Gatehouse.Preflight` accepts only a
`chromium-<rev>` directory. Lagrange `582cb193f` (task 5.5 of
`fail-a-gate-in-seconds-on-a-missing-input`) accepts the headless shell, but
every RESHER branch still pins `a2a819ae7`. The preflight had not run there
before: `e33e295f6` (the host heavy bound, converged 2026-11-16 02:55 MSK, five
minutes before the 03:00 timer) moved RESHER's prepush from `mix prepush` to
`mix gatehouse.run prepush`, which runs the preflight first. A host serves
products at different gatehouse pins, so the role installing only the headless
shell blocks every product whose pin predates `582cb193f`.

The version stamp also hid a pruned browser: the helper reinstalled only when
the stamp moved or the whole cache directory was gone, so a browser directory
removed by another checkout's `playwright install` (which prunes what no linked
package references) stayed missing until the Playwright version changed.

## Fault layer

Spec

## Proposed replacement

> ... and SHALL run `npx playwright install chromium chromium-headless-shell`
> from it, so the browsers are the ones the installed Playwright pins, when that
> version changed or a pinned browser's directory in the account's cache holds
> no `INSTALLATION_COMPLETE` marker. An install that leaves a pinned directory
> incomplete SHALL be named as a failed step and SHALL leave no stamp.

and the non-goal becomes "Browsers other than `chromium` and `chromium-headless-shell`".

## Behavior change?

**YES**

Each loop account's cache also holds the full `chromium-<rev>` (about 170 MB
per Playwright revision). The tests still run on the headless shell. S1's
command line names both browsers; S2 also covers a pruned browser.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [x] specs/deployment/spec.md (the sentence above)
- [x] proposal.md (the non-goal)
- [x] contract.yaml (no change: the scenarios keep their ids)
- [x] tasks.md (task 2.3)

## Alternatives considered

- Move every RESHER branch to a Lagrange pin at or after `582cb193f`. That is
  the lasting fix on the product side, but it blocks every RESHER landing until
  a pin change lands, and the next product on an older pin hits the same wall.
- Keep the headless shell only and drop the preflight's browser check in old
  pins. Not possible from the host: the check lives in the product's pinned
  dependency.

## Decision

By: person (owner)
Date: 2026-11-16
Rationale: option (a). A host serves products at different gatehouse pins, so the role installs both pinned browsers and reinstalls on a missing marker. RESHER also moves to a Lagrange pin at or after 582cb193f in its next pin bump.
