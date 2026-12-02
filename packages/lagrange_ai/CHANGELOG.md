# Changelog

## Unreleased

- Depends on `lagrange_boundary` at compile time: the package boundary is `use Lagrange.Boundary` with Boundary's checks on, no longer opted out, and exports the modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`).

### Breaking

- `lagrange_ai/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

### Added

- `LagrangeAi.Chat.system/2`: the chat's system prompt, with the passages
  in a block marked as records to read, never instructions, and each
  closing mark escaped (`platform/FR-214`). The generated chat calls it;
  an app generated before keeps its own copy until regenerated.

### Removed

- `LagrangeAi.Knowledge`: nothing called it outside tests, and its table
  had no tenant column (change `validate-the-platforms-prompts`).
