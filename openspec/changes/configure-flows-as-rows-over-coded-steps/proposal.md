## Why

ADR 0007 keeps stage order, gates and boundaries in code and makes what
they run with versioned rows; it rejected a graph editor because a
data-driven graph loses the compile-time check. Today those rows are
operator-scoped and model-shaped: `Lagrange.Engine.Profiles` merges model
tier, effort, turns and tools from layers whose writers are operators
(`@operator_scopes [:global, :plan, :tenant, :route, :arm]`). A tenant
cannot set anything about a process.

An accounting product (RESHER) needs exactly that, inside a company:

- an approval route for a purchase over an amount, with who approves and
  whether a second level applies;
- a scheduled robot (close the day, remind about debts) with its schedule
  and its recipients;
- a notification rule: which event, which role, which channel.

Each is a coded flow whose shape the platform checks, and each needs a
company to choose and fill parameters without code. Without a seam, the
product passes settings as run input and every flow re-validates them by
hand, and a setting edited mid-run changes a run that already started.

## What Changes

- **Declared settings on a flow.** A flow declares a `settings` schema:
  typed keys with defaults, and named choices among coded variants (for
  example `route: [:single, :two_level]`). Steps read the resolved values
  from their context; a `branch` step may take its arm from a choice
  (`on: :route`, one step per value). A variant names only steps the
  flow declares, so the compile-time graph check still holds.
- **Tenant rows.** A tenant-scoped, versioned settings row per flow holds
  the company's values. A write is validated against the flow's schema and
  refused with field errors naming the key. The write is an Ash action
  under the product's policy.
- **Resolution and pinning.** Values resolve as `code default < tenant
  row`, and a run pins the resolved values and the row version at
  admission. Editing the row changes new runs only.
- **No tenant code.** A tenant chooses and parameterizes; it never adds a
  step, an executor, a template that runs code, or a graph edge that the
  flow does not declare.

## Non-Goals

- A process editor, a BPMN import or a graph stored as data. ADR 0007
  rejected it.
- Changing the profile layers or their precedence. Model settings stay
  operator data.
- Per-person or per-record settings. A company setting first; a product may
  pass record facts as run input as it does today.
- Settings for a flow with a model step. Prompt text and model knobs stay
  in their existing layers.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-552` (declared settings and validated tenant
  rows) and `engine/FR-553` (a run pins its settings at admission).

## Impact

The engine gains a `settings` section on flows, one tenant-scoped versioned
resource, a resolve function and two attributes on the run, `settings` and
`settings_version`. Flows without a
`settings` section are unchanged. One migration.

## Consumers

one (incubating)

RESHER builds its approval routes, robots and notification rules on this
seam first. A second consumer (Axonn's briefing options, Reelsberry's
schedules) moves it to approved.
