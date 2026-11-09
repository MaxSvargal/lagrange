## Why

Published apps were going live with no stylesheet: todo.axonn.io sent the
page, but `/assets/app.css` returned 404. The publish ran `assets.deploy` inside
the release command, and when the release failed the publish swallowed the
error and started the app from source. Smoke checked only that `/` answered
200, so it passed an unstyled page. Nobody saw the failure until a person
opened the site.

## What Changes

- **The asset build is its own required step.** Once the candidate compiles,
  the publish runs `mix assets.deploy` (for an app that defines it) as its
  own step. A failure fails the build and shows the CLI's error, and the
  version already serving keeps serving. The release command no longer runs
  the asset build. A rollback in place rebuilds the assets.
- **Smoke checks the assets the page links.** After `/` answers, smoke fetches
  each same-origin stylesheet and script the page links. A missing asset, a
  non-200 answer or an empty body fails smoke, and the error names the path.
- **A live app's `assets.deploy` also bundles its script.** The generator's
  alias runs `esbuild <app> --minify` beside Tailwind, so a publish serves a
  minified bundle instead of the development build.

## Non-Goals

- Changing how the Tailwind and esbuild binaries reach a host. The prewarm
  set still supplies them.
- Checking assets on routes other than the first smoke route.

## Impact

- `lagrange_hosting`: `Probe.links_served/2`; `Publish.Phases` compiles assets
  as a required step, and its smoke and restore call the probe.
- `lagrange_gen`: the base `mix.exs` alias, plus the goldens.
- Capability: `platform`.

## Consumers

- Every product that publishes tenant apps (Axonn, Reelsberry).
  - Cost: a publish whose CSS does not build now fails instead of going live
    unstyled.
  - Escape hatch: none needed. The failure names the CLI's error, and the
    serving version stays up.
