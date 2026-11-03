## 1. The base template

- [ ] 1.1 Give both renders the `tailwind` dependency, the profile writing `priv/static/assets/app.css`, and `assets/css/app.css`; keep `assets/js/` and esbuild for `live`. Verify: `platform/FR-106/S1` in `packages/lagrange_gen/test/lagrange_gen/templates_test.exs`, oracle the profile's `--output` and the layout's link in both renders, and the re-recorded goldens.
- [ ] 1.2 Add the Tailwind watcher and the stylesheet live-reload pattern to `config/dev.exs.eex`. Verify: `platform/FR-106/S3` in the same file, oracle the watcher entry and the pattern.
- [ ] 1.3 Add the `assets.deploy` alias. Verify: `platform/FR-106/S2`, oracle a generated app that runs the alias with the pinned CLI and serves a rule for a class its template uses, skipped with a reason where no CLI is installed.

## 2. The publish

- [ ] 2.1 Confirm the publish runs the alias. Verify: `release_command/0` in `packages/lagrange_hosting/lib/lagrange/hosting/publish/phases.ex` names `mix assets.deploy`, unchanged.
- [ ] 2.2 Confirm the publish step's environment carries `MIX_TAILWIND_PATH`. Verify: read where the release step's environment is built; record the finding here.
