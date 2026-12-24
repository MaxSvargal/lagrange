## 1. Eject the culprit (`coding-loop/FR-1586`)

- [ ] 1.1 Write `coding-loop/FR-1586/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_culprit_test.exs` (`async: true`, a tmp repository with real branches, `mix gatehouse.affected` stubbed by a function returning a fixed explain text per entry, a temporary queue store); all red on the base, where a red train always bisects. Then add the per-entry selection on the merged tree (design D1) and the ejection with `land: [culprit_wait:]`. Needs the accepted spec change request on the bisection sentence (proposal.md). Fault-injection plan: make the scratch REF the merged tree itself (no file put back); every entry hits and none is ejected, caught by S1. Second: search a flaky red; S2 sees a selection run. Third: hold two entries when two hit; S1's variant holds an innocent one. Fourth: ignore the bound; S3 runs on. Oracle: a lander that always bisects passes S2 and S3 and fails S1. {tokens: 70000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/land_culprit_test.exs` green; S1 to S3 red on the base.

## 2. Focused runs and interaction (`coding-loop/FR-1587`)

- [ ] 2.1 After 1.1 and after the `pipeline-the-next-train-behind-the-one-in-flight` guard (`coding-loop/FR-1584`) is built, write `coding-loop/FR-1587/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_culprit_focus_test.exs` with the focused route stubbed; red on the base. Then add the focused runs, the interaction rule and the fallback. Fault-injection plan: judge a focused exit 75 as green; the fallback test S3 holds an entry. Second: hold the earlier entry on interaction; S2 holds the wrong one. Third: run every candidate at once; a variant with four candidates sees four runs. Fourth: hold on the first red without reading the others; S1's second red is lost. Oracle: a decision that always holds the last entry passes S2 and fails S1. {tokens: 60000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/land_culprit_focus_test.exs` green; S1 to S3 red on the base.

## 3. The nightly search (`deployment/FR-1585`)

- [ ] 3.1 Write `deployment/FR-1585/S1` to `S3` first in `packages/lagrange_host/test/lagrange_green_culprit_test.exs` over a fixture mirror with `green`, three first-parent landings and a stubbed focused run; red on the base, where no search exists. Then add the search to `lagrange-green` after a failed whole proof and the repair item. Fault-injection plan: search the commits from the tip down without stopping at `green`; S3 tests a commit at `green`. Second: file an item for a flaky test; S2 finds one. Third: move `green` after the search; S3 sees it moved. Fourth: bisect over all commits, not first-parent; S1 names a merged side commit. Oracle: a search that always names the tip passes S2's tip case and fails S1. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_host && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange_green_culprit_test.exs --max-cases 2` green; S1 to S3 red on the base.

## 4. The miss record (`coding-loop/FR-1588`)

- [ ] 4.1 After 1.1 and 2.1, write `coding-loop/FR-1588/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_selection_miss_test.exs` over a fixture land log; red on the base, where no miss record exists. Then append the rows of design D4 and print the weekly counts and the recall in the landing report. Fault-injection plan: write a row for every ejection; S2 finds one for `closure`. Second: count the rows of all repositories together; S3's two-repository fixture is wrong. Third: compute recall as misses over entries; S3 prints a different figure. Fourth: read the whole log, not 30 days; a variant with a 40-day-old row counts it. Oracle: a report that prints zeros passes S2 and fails S1. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/land_selection_miss_test.exs` green; S1 to S3 red on the base.

- [ ] 4.2 {no-behavior: measurement} After 1.1 to 4.1 are on main, read 30 days of miss rows and the nightly reds, record recall and answered rows in design.md, Evidence with `MEASURED <date>`, and revisit the 99 % bound. {tokens: 8000} {tier: standard}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `openspec validate eject-a-landings-culprit-by-its-failing-tests --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`. Verify each exits 0. {tokens: 10000} {tier: standard}
