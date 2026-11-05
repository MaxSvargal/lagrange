## Context

Axonn's task is one 1,661-line module. It does four jobs:

- it reads the DSL;
- it grades claims and creep;
- it runs scenario tests;
- it formats the result.

Six things in it are Axonn's:

- `Lagrange.Config.ash_domains(:axonn)`;
- `AXONN_REQUIRE_BROWSER` and `AXONN_INTEGRATION_CLI` as probes;
- `/etc/axonn/production-host`;
- the default app `axonn`;
- `AXONN_DB_HOST` deciding parallel runs;
- a solo task that starts `Axonn.Test.Container`.

## Decisions

### D1. One module per job, behind one public module

- `Gatehouse.OpenSpec.AshVerify` holds settings, `evaluate/5` and `grade/3`.
- Internal modules hold the jobs:
  - `Facts`: DSL introspection;
  - `Claims`: claims and matching;
  - `Vocabulary`: what is graded;
  - `Creep`;
  - `Scenarios`: runs, splitting, isolation;
  - `Output`.
- `Solo` is public, because a product's solo task calls it.
- The mix task only parses switches and prints.

Rejected: moving the one file as it is. It would break the package's
complexity ceiling, and a product would have to read 1,600 lines to change
one setting.

### D2. What was generalized

| Axonn | Package |
|---|---|
| task `openspec.ash.verify` | `gatehouse.openspec.ash_verify`, the package prefix; a product keeps the old name as a root alias |
| `Lagrange.Config.ash_domains(:axonn)` | `domains:` (a list, or an MFA); `nil` reads `Gatehouse.AshCodegen.domains/1` |
| default app `axonn`, found under `apps/` or `packages/` | `app:`, found under `openspec: [trees:]`; `nil` is the root |
| `AXONN_*` env probes | `capabilities:`, merged over `default_capabilities/0` |
| `/etc/axonn/production-host` | `/etc/lagrange/production-host`, the platform marker (`lagrange_host_marker`) |
| `AXONN_DB_HOST == ""` decides parallel runs | `parallel:` |
| `openspec.ash.verify.solo` hard-coded | `solo_task:`; `nil` runs one `mix test` per scenario |

These stay in Axonn:

- the container wrapper of the solo task;
- the env probes, as Axonn's settings;
- `verify.change`.

### D3. Configuration

A product adds keys under `openspec:` in `.gatehouse.exs`. Only
`Gatehouse.OpenSpec.AshVerify.settings/1` reads them. `Keyword.validate!`
refuses an unknown key. `grade-a-products-process-in-gatehouse-openspec`
adds `keys:` to the same list.

### D4. Exit grade

The order is unchanged: 3 beats 2, which beats 1, which beats 0.

- Exit 3 means any of these:
  - a missing capability;
  - an unknown capability;
  - an ungraded key;
  - an unknown resource;
  - an ungradeable scenario;
  - a contract that states nothing.
- Exit 2 means scope creep, or `--strict` with no baseline.
- Exit 1 means remaining work. An order-dependent scenario counts here only
  with `--order-dependent-is-work`.

`unknown_capabilities` is new. Axonn grades a name with no probe as
missing, so a typo reads as "this host lacks it". The package names the
typo instead.

### D5. Tests stay inside the change

A scenario's `test:` must resolve inside the change directory. This is
Principle X: the agent does not choose its grader.

Lagrange's platform contracts point at package tests, such as
`test/gatehouse/...` with `app: gatehouse`. The task reports those
scenarios ungradeable. They are graded by `openspec.check`'s scenario links
and by each package's suite, not by this task. This change's own
`proposed/contract.yaml` follows that pattern.

Rejected: letting a test outside the change grade a scenario. The rule
would be wrong for every product that uses `contract/` directories.

### D6. Ash is test-only

`gatehouse_openspec` names Ash only `only: :test`. It compiles the Ash
calls under `@compile {:no_warn_undefined, ...}`. A product that grades
has Ash, and one without Ash never calls `Facts`.

Rejected: a runtime dependency, which would put Ash into every
consumer's build.

## Reuse record

| Candidate | Verdict |
|---|---|
| Axonn's task and its 1,700 lines of tests | Adopted; ported with fixtures in place of Axonn resources |
| `Gatehouse.AshCodegen.domains/1` | Adopted as the default domains |
| `Gatehouse.OpenSpec.Tree.changes_dir/1` | Adopted for change paths |
| `LagrangeTestKit.ScenarioReport` | Adopted unchanged; a test added |
| `Gatehouse.OpenSpec.Contract` (reads `scenarios:`) | Kept for the process checks; the grader reads the whole contract |

## Enforcement

| Rule | Mechanism |
|---|---|
| No product name in the package | `verification/FR-068/S1`'s test (`contract_fixture_test.exs`) |
| Settings read in one place | `Keyword.validate!` in `settings/1` |
| Exit order | `verification/FR-1078` scenarios |

## Risks / Trade-offs

- `validate-the-platforms-prompts` task 2.2 rewords lines of the same
  schema and template.
  - Mitigation: this change does not touch schema lines 5, 59, 169 or 251,
    or template lines 3 and 71.
  - That task's finding 17 no longer holds for `gatehouse.openspec.ash_verify`.
- The task is named `gatehouse.openspec.ash_verify`, not Axonn's
  `openspec.ash.verify`, so a product's scripts and docs that call the old
  name break when it drops its copy.
  - Mitigation: task 4.2 has Axonn add the root alias
    `"openspec.ash.verify": ["gatehouse.openspec.ash_verify"]`. The two
    modules never collide, so Axonn may take the pin before it deletes its
    copy.
- The task stays one public entry. `Facts` depends on Ash's introspection
  API, which can drift between Ash 3.x minors. Mitigation: the settings
  test builds a real resource and checks every fact kind.

## Open Questions

None.
