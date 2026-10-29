# Changelog

## Unreleased

- Split from `lagrange_platform`. Config keys `Lagrange.Storage.Filesystem`,
  `Lagrange.Storage.Objects`, `Lagrange.Storage.Repository.Guard` and
  `Lagrange.Assets.Asset` move to `:lagrange_storage`; the old keys are read
  for one more pin and warn at boot. The workspace session registry starts
  from `Lagrange.Storage.Extension.children/1`, not `Lagrange.Platform.Supervisor`.
