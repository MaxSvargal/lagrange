## 1. Smoke asks the linked assets

- [x] 1.1 Add `Probe.links_served/2`: fetch the route, follow same-address redirects, then require each same-origin stylesheet and script to answer 200 with a body. Verify: `probe_links_served_test.exs` covers served, 404 named, empty, and redirect.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/probe.ex -- the empty-body check accepts `""`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/probe_links_served_test.exs -- "an empty linked stylesheet fails the smoke"
- [x] 1.2 Call it from `Phases` smoke and restore after `Probe.serves`. Verify: compile; check on prod after deploy that `/assets/app.css` answers 200 with a body.

## 2. The asset build is required

- [x] 2.1 Run `mix assets.deploy` as its own step in `Phases.compiled/1` and in a rollback in place, and remove it from the release command. Verify: a publish to prod builds the CSS or fails at `:assets` with Tailwind's error.
- [x] 2.2 A live app's `assets.deploy` alias also runs `esbuild <app> --minify`. Verify: the goldens and `mix test` in `lagrange_gen` pass.

## 3. Gates

- [x] 3.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
