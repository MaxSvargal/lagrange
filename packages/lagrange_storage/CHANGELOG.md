# Changelog

## Unreleased

### Breaking

- `lagrange_storage/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `Lagrange.Storage.Filesystem.root/0` is `@doc false`: no other package calls it now the sandbox reaper does not.

### Other

- Depends on `lagrange_boundary` at compile time: the `Lagrange.Assets` domain, the nine `Lagrange.Storage` boundaries and the test kit's `TestGitTemplate` have Boundary's checks on, no longer opted out, with each boundary's calls into the others listed in `deps:` (`platform/FR-144`).
- `suite/0` names the storage fakes and the storage root, and `Lagrange.Assets.Asset` defaults its project resource (`platform/FR-079`).
- Workspaces use `refs/lagrange/*` and `.lagrange-*`; old refs are read as a fallback (`deployment/FR-121`).
- A commit author's email domain follows the product: `agents.<product>.local`
  and `platform@<product>.local`.

- `Lagrange.Assets.Asset`'s `project_table` defaults to `"hosting_projects"`
  (`platform/FR-079`).
- `mix lagrange_storage.upgrade <from> <to>` moves storage's config keys
  from `:lagrange_platform` to `:lagrange_storage` (`platform/FR-075`).
- `mix igniter.install lagrange_storage` registers `Lagrange.Storage.Extension` in the product and writes its
  config keys the product does not set (`platform/FR-074`).
- Split from `lagrange_platform`. Config keys `Lagrange.Storage.Filesystem`,
  `Lagrange.Storage.Objects`, `Lagrange.Storage.Repository.Guard` and
  `Lagrange.Assets.Asset` move to `:lagrange_storage`; the old keys are read
  for one more pin and warn at boot. The workspace session registry starts
  from `Lagrange.Storage.Extension.children/1`, not `Lagrange.Platform.Supervisor`.

### Breaking

- `Lagrange.Storage.Repository.Guard` runs as the `repository_guard` boot
  check of `Lagrange.Storage.Extension`, before any child, not as the first
  child of `Platform.Application.children/3` (`platform/FR-068`).
  `Lagrange.Storage.Extension` is declared `default:` in the package's
  `lagrange_extensions` app env.

- Removed, as nothing in Lagrange or its products calls them:
  `Lagrange.Assets.Asset.states/0` and
  `Lagrange.Storage.Objects.Presign.max_seconds/0`.
