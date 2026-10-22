# Gatehouse.OpenSpec usage rules

- List `Gatehouse.OpenSpec` under `extensions:` in `.gatehouse.exs`; its
  paths come from `openspec:`.
- Take a new requirement id from `mix gatehouse.openspec.id_next`; never
  reuse a gap.
- A change's `status:` is one of the configured vocabulary; `draft` with a
  ticked task is `in-progress`.
- An archived scenario test opens with `# promoted-to: <path>` naming the
  live test that grades its behaviour.
- Key a test by its scenario id (`@tag scenario: "cap/FR-001/S1"`) or give
  the scenario a row in the `unlinked:` baseline.
