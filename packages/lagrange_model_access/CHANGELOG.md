# Changelog

## Unreleased

- Depends on `lagrange_boundary` at compile time: the `Lagrange.ModelAccess` domain, `LagrangeMedia`, the six `Lagrange.Platform.Ports` boundaries and the install task have Boundary's checks on, no longer opted out (`platform/FR-144`). `LagrangeMedia.Cost` and `LagrangeMedia.Providers.Gemini` are tagged `tier: :public`: the domain builds a `Cost` and delegates image calls to `Gemini`.
- BREAKING: `Images.topic/1` is `Images.topic/2`, taking the tenant and the project, and a batch broadcasts on `images:<tenant>:<project>`; a batch carries `tenant_id` (`engine/FR-618`).

- `Cli.Events.tool_events/1` carries an envelope's non-empty `parent_tool_use_id` as `:parent_tool_use_id` on every fact (`engine/FR-545`). `Catalog.builtin_tools/0` holds `Agent`, the current name of the sub-agent tool, beside `Task` (`agents/FR-550`).
- `PlanCap.fast_output` (default `false`; one migration) grants fast output, seeded `true` for `enterprise` only; the `seed_plan_caps` setup step (`Lagrange.ModelAccess.Seed.run/0`) upgrades a shipped enterprise cap that predates it. A launch with `fast: true` asks for it when `Catalog.fast?/2` says the model offers it on the Anthropic API (Opus 5.5): the CLI through `--settings {"fastMode":true}`, the API backend through `"speed": "fast"`, priced at the catalog's `fast_usd_per_mtok` (`model-access/FR-077`).
- `Lagrange.ModelAccess.Cli.Launch.confine/3` confines a host program to one directory with no network (`platform/FR-133/S4`). The extension's rows carry `SANDBOX_CREDENTIAL_KEY`, required of a release, and its `suite/0` sets the suite's credential key; a product drops its `config :ash_sandbox` lines.
- A call to a model the catalog does not price is priced from `OPENAI_COMPATIBLE_USD_PER_MTOK` (input and output USD per million tokens, `"0.5,1.5"`), or else at the catalog's highest input and output prices with the turn marked `cost_estimated`. The price counts toward `max_budget_usd` and the run's budget. `Catalog.price/2` now answers `{:ok, price}` or `{:estimated, price}`, never `nil` (`model-access/FR-070`).
- A Bedrock or Vertex region outside the region map no longer stops the boot: the binding's jurisdiction is `:unknown`, the boot logs one warning naming the region, `mix lagrange.doctor` lists it, and no residency ever resolves to it. A misspelled `OPENAI_COMPATIBLE_JURISDICTION` still stops the boot (`model-access/FR-063`).
- A `credential_key` boot check fails the doctor on a `SANDBOX_CREDENTIAL_KEY` the boot would refuse, with the boot's own rule and no part of the value (`platform/FR-073`).
- The extension's `suite/0` names the suite's fakes, and its defaults sit in the package (`platform/FR-079`).
- The MCP server is named after the product (`model-access/FR-059`); stored `mcp__axonn__say` events still read as narration.
- `Launch.cgroup_base/0` defaults to `<product>/model_access`;
  `:cgroup_base` still overrides.

- A CLI grant expires a day after it is granted; a sweep every ten minutes
  revokes the expired ones (`model-access/FR-054`).
- `mix igniter.install lagrange_model_access` registers `Lagrange.ModelAccess.Extension` in the product and writes its
  config keys the product does not set (`platform/FR-074`).
- Host roles `agent_cli` and `media_programs` move here from axonn's
  `buildtools`, with the `model_access` Molecule scenario
  (`deployment/FR-095`).
- `LagrangeMedia.*` moved in from `lagrange_media`, which is gone: model access
  was its only dependent. Module names are unchanged.

### Breaking

- `lagrange_model_access/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `Lagrange.ModelAccess.Extension` is declared `default:` in the package's
  `lagrange_extensions` app env; the kernel no longer names it.

- Removed, as nothing in Lagrange or its products calls them:
  `Lagrange.ModelAccess.Api.TenantKey.provider/0`,
  `Lagrange.ModelAccess.Api.Tools.builtin_names/0`,
  `Lagrange.ModelAccess.Backend.provider/1`,
  `Lagrange.ModelAccess.Backend.recorded_backends/0` and
  `Lagrange.ModelAccess.Cli.Events.redacted_thinking_marker/0`.
