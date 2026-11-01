## Why

Axonn archived `sign-an-agents-browser-in` without syncing `testing/FR-087`,
because `testing` is read from Lagrange's living spec. The task and its
compile test are already here, under a requirement id the spec does not
hold. Living specs also name tasks this repository does not have, and one
skill that was renamed.

## What Changes

- `testing/FR-087` arrives with the text Axonn archived.
- `lagrange.config.resolve`, `.export` and `.import` replace their old names.
- `mix axonn.experiment.replay`, `mix axonn.prompt.render`, `mix mutants.check`
  and `mix design.lint` are named as Axonn's, beside the Lagrange module or
  role a requirement holds.
- `web-shell/FR-407` names the `old_names` rule, which is what checks it here.
- `verification/FR-055/S3` names `lagrange-framework`.

## Non-Goals

- No product code changes.
- No new gate. `verification/FR-041` stays graded in Axonn.
- `docs/agents` and code docs that still name these tasks stay as they are.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`, `admin-console`, `verification`, `web-shell`.

## Impact

Spec text, three baseline rows for scenarios graded in Axonn, and a scenario
tag on the kit test that grades `testing/FR-087/S4`.
