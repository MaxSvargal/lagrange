## Why

The owner asked what the generators still lack ("чего конкретно не хватает? ... проверь и засинхронизируйся"). Axonn's production run `01a1eeea-d03c-7094-b24f-7556f404fe08` (2026-11-19, a to-do list) answers it. The coder spent 20 minutes and 46k output tokens. Its tool calls show where:

- **Binding drawn forms by hand.** The designer drew `components/design/home/main.html.heex` with its own task form and toggle button, and `components/design/sign_in/main.html.heex` with sign-in and sign-up tabs. The generators already make the operations (`lagrange_gen.gen.operation`, the `toggle` form) and the accounts (`lagrange_gen.gen.accounts`). `LagrangeGen.Mounts` places a generated form only where nothing submits the operation (`packages/lagrange_gen/lib/lagrange_gen/mounts.ex:76`), and after `keep-the-generator-off-templates-it-did-not-write` (`platform/FR-232`) the generator edits no drawn template. So the coder bound each drawn form by hand. It used `sed` and Python on the templates, renamed `name="id"` to `task[id]`, rewrote the auth controller's messages, and changed the user's register action to accept the drawn fields.
- **Reading platform sources.** It read `vendor/lagrange_app/lib/lagrange_app/probe.ex` in five slices (lines 100–260, 354–370, 1000–1100 and 1511–1600, plus a grep of its functions), and `deps/phoenix_test` and `lazy_html` sources, to learn why a probe finding fired and how a test helper behaves.

## What Changes

- **A drawn form binds to an operation on request** (`platform/FR-311`). `mix lagrange_gen.bind.operation OPERATION --template PATH [--form N]` edits only the named form in a drawn template: its submit target, the input names of the operation's form, a hidden row id where the operation needs one, and the slot for the refusal sentences. Inputs it cannot match are reported, not removed. It writes the operation's test against the drawn page. This is the explicit request that `platform/FR-232` leaves to the template's author, so the generator still makes no edit nobody asked for.
- **A drawn sign-in or sign-up page binds to the accounts** (`platform/FR-312`). `mix lagrange_gen.bind.accounts --template PATH` binds each form in the template that holds an email and a password input to `/sign-in` or `/sign-up`. Extra fields map to the register action's accepted attributes, and are added to it when they are missing. The forms' error places get the accounts' messages. Tabs, layout and copy stay as drawn.
- **A probe finding says its fix** (`platform/FR-313`). Each finding of `LagrangeApp.Probe` carries its rule id and a one-line fix. `lagrange_app`'s usage rules list every rule, together with the test helpers a generated application's acceptance tests use. A coder then has no reason to read the probe's or the test library's source.

## Non-Goals

- No change to which templates the generator edits uninvited (`platform/FR-232`).
- No new operation kinds: create, update, delete and toggle already exist.
- No styling. A bound form keeps the drawn markup and classes.
- The warm mix node stays in `accelerate-the-build-agent` (L6) and is not duplicated here.

## Metric

- Coder tool calls that read `vendor/` or `deps/` sources in Axonn production: 13 in run `01a1eeea`. Target: 0 in a run that binds drawn pages.
- Coder edits to drawn form markup made with `sed` or a script: 6 in run `01a1eeea`. Target: replaced by one `bind` call per form.

## Risks and decided questions

- **Q1. How is an input matched to a field?** By `name` first, then by the label's text against the field's humanized name, then by input type for a single candidate. Anything left over is reported with its line.
- **Q2. What if the drawn form posts somewhere already?** The bind replaces the submit target and reports the old one.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-311`, `platform/FR-312` and `platform/FR-313`.

## Impact

- New tasks `lagrange_gen.bind.operation` and `lagrange_gen.bind.accounts`, which reuse `LagrangeGen.Forms`, `LagrangeGen.Operations`, `LagrangeGen.Accounts` and `LagrangeGen.OperationTest`.
- `packages/lagrange_app/lib/lagrange_app/probe.ex`: rule ids and fixes on findings.
- `packages/lagrange_app/usage-rules.md`: the rules and the test helpers.

## Consumers

- Axonn: its coder's method (`apps/axonn/lib/axonn/build/roles/coder/method.md`) names the two bind tasks for drawn pages, and reads the usage rules instead of the vendor sources.
  Cost: a method line and re-recorded prompt fixtures.
  Escape hatch: a coder may still bind by hand. The tasks are opt-in.
- Reelsberry: its drawn pages can use the same tasks. The probe findings change their text only.
  Cost: none.
  Escape hatch: the same.
