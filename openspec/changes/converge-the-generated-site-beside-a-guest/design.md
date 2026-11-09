## Context

`LagrangeHost.Molecule.run/3` looks for a scenario in the product's `ops/ansible/molecule/NAME` first. A test can therefore write a whole product root in its tmp dir, generate the site there and point a scenario at it.

## Decisions

- D1. The fixture's scenario `converge.yml` is `- import_playbook: ../../site.yml`, so the converge runs the generated plays exactly. Molecule's `idempotence` step gives the second converge.
- D2. The verify step copies the product root into the container as the drift tree and runs `product-drift-summarize` with the same playbook, then asserts `changed == 0 and failed == 0` in the summary.
- D3. `--skip-tags runtime` through the provisioner's `options`, since the runtime roles need a release the fixture has no build of.
- D4. The guest is declared and gets its accounts and ids; no guest tree is converged, as `cohost` does that.

## Risks

- One run takes the length of a full converge (tens of minutes). It runs in prepush's docker tier only, never at precommit.
