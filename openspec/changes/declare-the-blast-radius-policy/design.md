## Context

See proposal.md, Why. A change's `blast_radius:` (`contained`,
`coupled`, `critical`) is read from `.openspec.yaml` by
`Lagrange.Loop.Tasks.radius/2` and by `Gatehouse.OpenSpec.Metadata`.
What a radius demands is then decided by six readers, each with its own
literal:

| Reader | Today |
|---|---|
| `Lagrange.Loop.Preflight.mutants/1` (`packages/lagrange_loop/lib/lagrange/loop/preflight.ex:115-124`) | `critical` and no command of `finish: [critical:]` matching `=~ "gatehouse.mutate"` refuses |
| `Lagrange.Loop.Finish.commands/3` (`finish.ex:19-27`), called by `Runner.settle/3` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:704`) | runs `config[:finish][radius]` strings through `sh -c` |
| `Lagrange.Loop.Config` (`packages/lagrange_loop/lib/lagrange/loop/config.ex:46`, `:168`, `:462-470`) | `@radii`; merges `[shape: [], critical: []]` into `finish:`; reviewer and fallback models differ from the coder's for every radius |
| `Gatehouse.OpenSpec.Escalation.critical/1` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/escalation.ex:55-57`) | `blast_radius == "critical"` escalates to the person |
| `Lagrange.Loop.Steward.Deny` (`deny.ex:90-91`) | the same, for the steward |
| `Lagrange.Loop.Watch.critical/2` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:646-664`, `:1178-1196`) | a finished `critical` change opens `archive:critical:<id>` |

`openspec: [mutate: "mix gatehouse.mutate"]` (`open_spec.ex:33`) already
names the mutation command once. The kernel of
`rebuild-the-gates-on-one-check-kernel` derives each step's command as
`mix gatehouse.step <id>`. The registry of
`declare-every-rule-in-one-registry` gives a rule its points.

## Goals / Non-Goals

Goals: one declaration per radius of what it demands; a finish step
named by id, never by command text; every reader reads that
declaration; a product can raise a radius's demands and cannot lower
`critical`'s.

Non-goals: see proposal.md. Design-level: the defaults reproduce
today's behaviour exactly, so a product with no `radius:` key sees no
change but the refusal of the old key.

## Decisions

### D1. The module and the key

`Gatehouse.OpenSpec.Radius` lives in `gatehouse_openspec`, because
`Escalation` reads it there and `lagrange_loop` already depends on
`gatehouse_openspec` (`packages/lagrange_loop/mix.exs:52`). Its key is
`openspec: [radius: [...]]`, declared through the settings schema of
`declare-gatehouse-settings-in-one-schema` as part of the `openspec:`
section `Gatehouse.OpenSpec` validates.

    %Gatehouse.OpenSpec.Radius{
      name: :critical,
      finish: [:mutate],
      review: :other_model,
      approve: :person,
      accept: :person
    }

`policy/1` takes the settings and returns the three structs;
`of/2` takes the settings and a change's radius. `radii/0` replaces
`@radii` in `Lagrange.Loop.Config` and `~w(contained coupled critical)`
in `Tasks`, `PersonFiles` and `PersonMigration`.

Alternative: the policy under `loop:`. Rejected: `Escalation` is in
`gatehouse_openspec` and must not read the loop's section, and a product
without the loop still approves changes by radius.

### D2. What a product may change

| Field | Values | Rule |
|---|---|---|
| `finish:` | step ids | append-only for `critical` (a product's list is merged after `:mutate`); free for the others |
| `review:` | `:other_model` | the only value today; the key exists so one place says it |
| `approve:` | `:orchestrator`, `:person` | `critical` is fixed at `:person` |
| `accept:` | `:runner`, `:person` | `critical` is fixed at `:person` |

The fixed fields are the rule `radius.critical_person` of class
`security`, marked `fixed` in the registry
(`declare-every-rule-in-one-registry`, D8), so neither a radius key nor a
rule override can lower them.

### D3. Step ids

A step id is an atom. `:mutate` resolves to the `openspec: [mutate:]`
command, so its command stays configurable in one place. Any other id
resolves to `mix gatehouse.step <id>` when the kernel's registry holds
the id, and fails the load otherwise (`coding-loop/FR-538/S4`).
`Finish.commands/3` becomes `Finish.steps/3`, running each resolved
command and naming the radius and id in a failure.

`loop: [finish: [shape:]]` is not a radius key: it is the shape check of
locked changes (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:963`) and stays a command list under `loop:`.

### D4. The readers

- `Preflight.mutants/1` becomes `Preflight.finish_steps/1`: for each
  change, for each id of its radius's `finish:`, a step that does not
  resolve, or `:mutate` with an empty `openspec: [mutate:]`, refuses
  naming the radius, `openspec: [radius:]`, the id and, for `:mutate`,
  `openspec: [mutate:]`. Its preflight id (`declare-every-rule-in-one-registry`,
  task 2.2) stays `mutants`, renamed `finish_steps` with the old id as
  an alias.
- `Escalation.critical/1` becomes `Escalation.person_radius/2`: escalates
  when the radius's `approve:` is `:person`, reason "is `blast_radius:
  <radius>`, approved by the person (`openspec: [radius:]`)".
- `Steward.Deny` calls the same function.
- `Watch.critical/2` becomes `Watch.person_accept/2`, keyed
  `archive:<radius>:<id>`; the `critical` key is unchanged.
- `Config.independent!/2` runs for each radius whose `review:` is
  `:other_model`.

### D5. The literal check

`radius_literals` reads `lib/**/*.ex` of `gatehouse_openspec` and
`lagrange_loop` as quoted code and fails on a `==`, `!=`, `in`, `case`
clause or keyword key comparing a value to `"critical"`, `:critical`,
`"coupled"`, `:coupled`, `"contained"` or `:contained`, outside
`Gatehouse.OpenSpec.Radius` and the parse functions that validate a
`blast_radius:` value (allowed by module and function name in the
check). It runs as a check of `Gatehouse.OpenSpec.checks/0`.

### Enforcement of each rule this change adds

| Rule | Mechanism |
|---|---|
| `coding-loop/FR-538` | `Gatehouse.OpenSpec.Radius.policy/1` at settings load; `Lagrange.Loop.Config.load/1` for the old key |
| `coding-loop/FR-539` | `Lagrange.Loop.Finish.steps/3`; `Lagrange.Loop.Preflight.finish_steps/1` |
| `coding-loop/FR-540` | `Escalation.person_radius/2`, `Steward.Deny`, `Watch.person_accept/2`, `Config.independent!/2`; the `radius_literals` check |

## Reuse record

- `openspec: [mutate:]` (`open_spec.ex:33`): adopted as the command of
  `:mutate`; not duplicated in the policy.
- `mix gatehouse.step <id>` (`rebuild-the-gates-on-one-check-kernel`):
  adopted for every other step id.
- `Gatehouse.Rules` (`declare-every-rule-in-one-registry`): adopted;
  the policy's rules and the `fixed` mark come from it.
- `Lagrange.Loop.Finish.commands/3`: reused as `steps/3`, the same loop
  over resolved commands.
- `Gatehouse.OpenSpec.Metadata.text/2` and `Tasks.radius/2`: kept as the
  only readers of `blast_radius:`.
- A per-radius `loop: [models:]` entry (`coding-loop/FR-022`):
  considered as the home of `review:`. Not adopted: it says which model,
  not whether separation is required.

## Risks / Trade-offs

- [RESHER's config load fails on the old key the day it bumps] -> the
  refusal names the new key and the line is redundant; the bump task in
  RESHER deletes it. Accepted over a silent alias, which keeps two
  sources.
- [The literal check flags a legitimate parse] -> the allow list is by
  module and function; a new parser is added there in review.
- [An open change states the old form] -> `coding-loop/FR-020` and
  `FR-021` in `review-and-land-a-finished-change`; Migration Plan.

## Migration Plan

1. Land `Gatehouse.OpenSpec.Radius` with the defaults and every reader
   switched, behaviour unchanged (tasks 1 to 3).
2. Delete Lagrange's `finish: [critical:]` line in the same commit as
   the old key's refusal (task 1.2).
3. Before this change is approved, the orchestrator amends
   `review-and-land-a-finished-change`: `coding-loop/FR-020`'s "the
   commands `loop: [finish:]` names for the change's radius" becomes
   "the finish steps of the change's radius (`coding-loop/FR-539`)", and
   `coding-loop/FR-021` drops the clause "a `critical` change whose
   `finish: [critical:]` names no `mix gatehouse.mutate` command" and its
   S3, which `coding-loop/FR-539/S2` replaces.
4. RESHER deletes its line on the bump.
Rollback: revert the commit; the old key and literals come back
together.

## Forward review

### Related changes

`mix gatehouse.openspec.related "blast radius critical finish mutate"`:
`coding-loop/FR-019`, `FR-020`, `FR-021` (open, amended, Migration
Plan), `coding-loop/FR-022` (read, unchanged). The plan's owners:
`rebuild-the-gates-on-one-check-kernel` and
`declare-every-rule-in-one-registry` (depended on),
`review-and-land-a-finished-change` (amended).

### Options

One-way door: the `openspec: [radius:]` key and its field names are a
settings interface every product writes.

Criteria, in order: one source per radius; no decision by text; a
product cannot lower `critical`; no new dependency between packages.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Keep `loop: [finish:]`, test the command list for the `openspec: [mutate:]` value | low | each reader keeps its literal | text matching stays | ~40 |
| B. A policy module in `gatehouse_openspec` (chosen) | medium | one struct per radius | the old key's refusal | ~350 |
| C. Radius as rules only, no struct | medium | every reader queries the registry | the registry must load in `Escalation` hot paths | ~400 |
| Choice | B | | | |

Switch if: a product needs a fourth radius; then `radii/0` reads it
from the key, and the literal check already keeps readers generic.

### Load and time budget

`policy/1` reads settings already loaded by every reader; no extra file
read. Preflight resolves at most three ids per radius against the
kernel's registry, in memory.

### Complexity

O(radii x steps), at most 3 x 5.

### Resource bounds

No process. A finish step runs as today's finish command, under the
runner's existing bounds.

### Recursion and re-entry

`:mutate` runs `mix gatehouse.mutate`, which runs tests, not the runner;
no step re-enters the loop.

### Failure and degraded mode

Bad settings fail the load naming the key (`FR-538`), before any coder
turn. A failing step parks the change with the finding, as a failing
finish command does today.

### Security and tenancy

`critical`'s person approval and acceptance are fixed (D2) and are
security rules in the registry. The policy holds no secret.

### Public interface

New: `openspec: [radius:]`, `Gatehouse.OpenSpec.Radius`, step ids in a
radius's `finish:`, the inbox key `archive:<radius>:<id>`. Removed:
`loop: [finish: [contained:, coupled:, critical:]]`, refused with a
pointer.

### Observability

`mix gatehouse.rules` lists the policy per radius; preflight and finish
findings name the radius and step id, so a run event says which demand
failed.

### Second and third step

A product that wants coupled changes mutation-tested adds `:mutate` to
`coupled:`. `know-who-drives-the-loop` can read `approve:` to decide who
may start a radius.

### Grounding

Checked on `draft/rules-gates` at `56e74905a`:

- `packages/lagrange_loop/lib/lagrange/loop/preflight.ex:115-124`:
  `Enum.any?(List.wrap((start.config[:finish] || [])[:critical]), &(&1
  =~ "gatehouse.mutate"))`.
- `packages/lagrange_loop/lib/lagrange/loop/finish.ex:19-27`:
  `commands/3` runs `config[:finish][radius]` with `sh -c`.
- `packages/lagrange_loop/lib/lagrange/loop/config.ex:46` `@radii
  [:contained, :coupled, :critical]`; `:168` `Keyword.merge([shape: [],
  critical: []], &1)`; `:462-470` `independent!/2`.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/escalation.ex:55-57`
  and `packages/lagrange_loop/lib/lagrange/loop/steward/deny.ex:90-91`:
  `blast_radius == "critical"` means the person approves.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex:646-664`,
  `:1178-1196`: `archive:critical:` inbox item.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex:33`:
  `mutate: "mix gatehouse.mutate"`.
- `./.gatehouse.exs:181`: `finish: [critical: ["mix gatehouse.mutate"]]`;
  RESHER `.gatehouse.exs` line 20: the same.
- `openspec/changes/review-and-land-a-finished-change/specs/coding-loop/spec.md:54-68`
  (`FR-020`) and `:317-340` (`FR-021`, S3).
