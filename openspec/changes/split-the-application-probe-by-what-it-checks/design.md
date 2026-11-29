## Context

See proposal.md, Why. The probe drives a generated application through its
endpoint and prints one JSON finding per line. Its sections call each other
in one direction: `report/1` and `findings/2` call the sections, the sections
call `Submit` and `Rows`, and `Submit` reads the visitor connection the
`People` section stored. Nothing outside `lagrange_app` names a private
function, so the split is internal.

## Evidence (MEASURED 2026-11-24, origin/main 526adf831)

| Section | Lines in `probe.ex` | Size |
|---|---|---|
| public functions, plan and start | 1-222 | 222 |
| navigation | 223-355 | 133 |
| operations (toggles, deletes, forms, submissions) | 356-1057 | 702 |
| submitting (visit, connection, form pages) | 1058-1279 | 222 |
| the rows (samples, seeds, foreign rows, form values) | 1280-1520 | 241 |
| people (sign-up, own rows) | 1521-1643 | 123 |
| reads (a read that leaks another owner's row) | 1644-1697 | 54 |
| roles (an operation a role denies) | 1698-1770 | 73 |
| plans (an operation a billing plan denies) | 1771-1938 | 168 |
| the rest | 1939-1956 | 18 |

- 6 `def` and 161 `defp` (`grep -c`); `probe/form.ex` 270 lines and
  `probe/rule.ex` 180 lines were split out before.
- Process dictionary: 8 call sites over 3 keys, listed in proposal.md.
- Tests: `test/lagrange_app/probe_test.exs` (185 lines, 9 tests),
  `test/lagrange_app/probe_findings_test.exs` (42 lines, 2 tests), with the
  fixture `test/support/probe_fixture.ex` (531 lines); `lagrange_gen`'s
  `packages/lagrange_gen/test/lagrange_gen/bind_operation_test.exs:78` asserts that generated tests call
  `findings/2`.
- Finding kinds by test coverage (a test file names the `check` value):
  `submit` 7, `delete` 6, `role` 3, `form` 2, `plan` 2, `toggle` 2,
  `navigation` 1, `not_probed` 1, and `empty`, `link`, `not_covered` 0.
- `fit-every-package-under-its-complexity-ceiling` task 6.1 is ticked on a
  split that did not happen (`openspec/changes/fit-every-package-under-its-complexity-ceiling/tasks.md:63`).

## Goals / Non-Goals

Goals: one module per responsibility; one owner of the hidden state; the
public interface written down as types. Non-goals: changing a finding, the
order of the output lines, the rules in `Probe.Rule`, or what the probe
probes. `LagrangeApp.Wiring` (593 lines) is not touched.

## Target interface

Public, unchanged (`@moduledoc tier: :public`):

```elixir
defmodule LagrangeApp.Probe do
  @type plan :: %{
          app: atom(),
          web: module(),
          endpoint: module(),
          repo: module() | nil,
          accounts: module()
        }
  @type finding :: %{optional(String.t()) => term()}

  @spec command() :: String.t()
  @spec main() :: :ok | no_return()
  @spec plan() :: plan()
  @spec report(plan()) :: :ok
  @spec findings(atom() | String.t(), plan()) :: {[map()], [finding()]}
  @spec required?(module(), atom()) :: boolean()
end
```

Internal (`@moduledoc tier: :internal`), each with one entry function the
facade calls:

| Module | Entry | Holds |
|---|---|---|
| `LagrangeApp.Probe.State` | `%State{endpoint, live?, pages, records, accounts, billing}` | the map `started/1` builds today |
| `LagrangeApp.Probe.Navigation` | `findings(State.t())`, `pages(router)` | navigation, walk, hrefs, empty pages |
| `LagrangeApp.Probe.Operations` | `findings(State.t(), operation)`, `driven/2` | toggles, deletes, forms, submissions |
| `LagrangeApp.Probe.Submit` | `submit/5`, `visit/3`, `form_page/2` | the requests the probe sends |
| `LagrangeApp.Probe.Rows` | `sample/2`, `seeded/2`, `foreign_row/2` | rows and form values |
| `LagrangeApp.Probe.People` | `people(State.t(), plan)` | sign-up and own rows |
| `LagrangeApp.Probe.Reads` | `findings(State.t(), operations)` | leaked reads |
| `LagrangeApp.Probe.Roles` | `findings(State.t(), operations)` | role denials |
| `LagrangeApp.Probe.Plans` | `findings(State.t(), operations)`, `billing/3` | plan denials |
| `LagrangeApp.Probe.Visitor` | `conn/1`, `put_conn/1`, `owner/0`, `put_owner/1`, `holder/1`, `put_holder/2` | the three process-dictionary keys |

`report/1` keeps its order: navigation, operations, reads, roles, plans,
empty.

## Decisions

### D1. Move, then delegate; no rewrite

Each section moves verbatim into its module, its private functions made
public only where another section calls them (`@doc false`). This follows
`split-the-runner-by-responsibility` and the earlier `Probe.Form` and
`Probe.Rule` splits. Alternative: rewrite the operations section around a
table of operation kinds (rejected: a behaviour change hides in a rewrite,
and the proof here is "the same tests stay green").

### D2. The process dictionary stays, behind one module

The probe runs inside one ExUnit test process (`packages/lagrange_app/lib/lagrange_app/probe.ex:41-58`), so the
process dictionary is a correct store; the defect is that three sections
read it by key. `Probe.Visitor` owns the keys. Alternative: thread the
visitor connection through `State` (rejected for this change: it changes
every section's arity and the order of side effects, so it is not a pure
move; a later change may do it with this module as the one place to edit).

### D3. A struct for the internal state, a type for the public plan

`State` becomes a struct so a missing key fails at compile time. The `plan`
map stays a map, because tests and generated code pass a literal map
(`packages/lagrange_app/test/lagrange_app/probe_test.exs:10-24`); a type names its keys.

## Reuse record

- `LagrangeApp.Probe.Form`, `LagrangeApp.Probe.Rule`: the existing split
  pattern; adopted.
- `split-the-runner-by-responsibility` (approved): same move-then-delegate
  method with an unchanged test diff as its oracle; adopted.
- `LagrangeTestKit.Owner`: tracks a test's owner across processes; not
  adopted, the probe's state never leaves its process.
- `prove-a-refactor-keeps-behaviour` (approved, not built): its
  `mix gatehouse.behaviour --base` would compare traced calls; used as an
  extra proof once it lands, not required.

## Risks / Trade-offs

- [Thin coverage for three finding kinds] tasks 1.1 to 1.3 write
  characterization tests first, red on a planted fault.
- [A section calls another's private helper] D1 makes it a `@doc false`
  public function of the owning module; `mix xref graph` must show no cycle
  between the new modules (task 3.2).
- [Collision] `fit-every-package-under-its-complexity-ceiling` edits other
  packages; no open change edits `probe.ex` (searched 2026-11-24).

## Migration Plan

One lane, one commit per task. Rollback is a revert; no data or interface
moves.
