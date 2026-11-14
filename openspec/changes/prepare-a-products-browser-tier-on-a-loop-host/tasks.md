## 1. Row check

- [x] 1.1 Write `deployment/FR-358/S4` first in `packages/lagrange_host/test/loop_host_checkouts_test.exs`; red with no `assets` rule in `LagrangeHost.LoopRows`. Then accept `assets` as a relative path without `..` and refuse the rest naming the row. Verify S4. Fault-injection: drop the `..` clause of `relative_dir?/1` / Caught-by: S4 (run 2026-11-13).

## 2. Role steps

- [x] 2.1 Write `deployment/FR-358/S1` and `S2` first (stubbed `lagrange-as`, `npm`, `npx`); red with no commands. Then add `tasks/browser.yml` (lock-hash and Playwright-version stamps under `~/.local/state/lagrange/`), included from `tasks/repo.yml` for the loop checkout and from `tasks/prepush.yml` for each seat clone, only for rows with `assets`. Verify S1 and S2. Fault-injection: drop the Playwright-version stamp write / Caught-by: S2 and the helper test of S1 (run 2026-11-13). Seat clones are made `--no-checkout` and each prepush run ends with `git clean -fdx`, so a converge cannot install there; the same `lagrange-browser` helper runs inside `lagrange-prepush` after `mix deps.get`, with `assets/node_modules` kept across the clean, and its stamps (keyed by clone name) make a run with an unchanged lock file a no-op.
- [x] 2.2 Write `deployment/FR-358/S3` and `S5` first; red with no warning. Then record a failed step as `lagrange_repo_setup` does and add the `ldd` read of the browser binary naming unresolved libraries. Verify S3 and S5. Fault-injection: write the npm stamp before `npm ci` runs / Caught-by: not caught by S3, because the helper also reruns when `node_modules` is missing, so the stamp alone never skips a failed install; S3 is graded by its npm-ERR and rerun assertions (run 2026-11-13).

## 3. Host

- [ ] 3.1 {person: person/001-converge-the-browser-tier-on-the-dev-server.md} Add `assets: assets` to the RESHER row, converge the dev server, run RESHER's `mix prepush` browser tier as `dev1`, and record the result as `MEASURED`. {no-behavior: a reading on the real host; the logic is graded by 1.1 to 2.2}

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate prepare-a-products-browser-tier-on-a-loop-host --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
