## Context

See proposal.md, Why. `testing/FR-1212` (approved, not built) checks `deps`
against `mix.lock` and the existence of `assets/node_modules` and ends with
status `environment`. `gates/FR-016` (`mix gatehouse.doctor`) checks
`mise.toml` pins, Docker, ports and disk as a separate command.
`testing/FR-1076` checks Docker before the Docker tier. The `environment`
status is `testing/FR-1059`. Keep-going and the failures file are
`gates/FR-019` and `FR-020`.

## Goals / Non-Goals

**Goals:** every missing input is named in seconds, with its fix, as an
`environment` result the reactor can classify (draft
`act-on-every-red-verdict-at-once`, class `env`); the first real failure is
seen when it happens.

**Non-Goals:** installing or repairing; changing keep-going.

## Decisions

- **D1. One preflight, composed from the existing checks.** The gate runs
  the `testing/FR-1212` checks, the doctor checks of `gates/FR-016` and the
  new ones as step 0, in parallel, each with a 2-second timeout, so the
  whole stays under 10 seconds. A check that times out is a gap.
- **D2. Lock against install, by hash.** `npm ci` writes
  `node_modules/.package-lock.json`; the check compares the hash of the
  lock's `packages` with it. Existence of `node_modules` (FR-1212) misses a
  lock that moved after install.
  Only the locks whose directory a step of the run lists in `npm`
  (`Gatehouse.Step`, task 5.4) are checked, with the browser of each, so a
  lock kept for a tool run by hand does not stop a run none of whose steps
  reads it (SCR-002). A caller that names no steps checks every lock. A
  product declares `npm: ["assets"]` on the steps that run its assets, the
  asset build and the browser tier.
- **D3. Browser revision from the package.** Playwright pins its browsers to
  the package version: the check reads the needed revision from the
  installed `playwright-core` `browsers.json` and looks for it in
  `PLAYWRIGHT_BROWSERS_PATH` or the default cache.
- **D4. Database and disk by probe.** A TCP connect and one `SELECT 1` to the
  configured test database within 2 seconds; free disk from `df` against the
  floor of `keep-a-hosts-workspace-under-a-ceiling`.
- **D5. Exit 75.** `EX_TEMPFAIL` marks "try again after a repair"; the host
  scripts and the reactor read it as `env`.
- **D6. The mode check reads the index.** `git ls-files -s` gives mode and
  object; the step reads the first two bytes of each 100644 blob. It is a
  static step, so it runs in the static tier before the test tiers.
- **D7. Publish on step end.** The gate's step runner already knows when a
  step ends; it prints and appends `step_red` there, instead of at the
  summary. `affected` sorts its selection with changed test files first; the
  cheap ones fail first, as fail-fast ordering advises.

## Edge cases

- **Concurrent verdicts:** two seats checking one database share it read
  only.
- **Host reboot mid-run:** a preflight holds no state.
- **Stale mirror:** not in this path; the base check is draft
  `judge-every-verdict-against-the-mirror`.
- **Wrong classification:** a check that wrongly reports a gap blocks the
  run with a named item; the test of each check covers the present case
  (FR-1236/S4).
- **Partial batch, notifications lost:** the `step_red` event is in the
  stream; the alarm covers loss.

## Reuse record

- `testing/FR-1212` and `mix gatehouse.lane.setup` (`testing/FR-1213`).
- `mix gatehouse.doctor` (`gates/FR-016`) and its mise checks.
- `testing/FR-1076` Docker probe; `testing/FR-1059` environment status.
- `gates/FR-019` keep-going and `gates/FR-020` failures file.
- `deployment/FR-358` seat preparation, which this check verifies.

## Risks / Trade-offs

- [A slow network database makes the probe flaky] -> the timeout is 2
  seconds and the result names the probe, so a flake is visible and
  classified `env`, not `code`.
